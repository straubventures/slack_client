# Main orchestration job. Processes a feature request through the full pipeline:
# normalize → classify risk → invoke Claude → validate → create PR → notify.
#
# Uses Solid Queue (Active Job) backed by MySQL — no Redis required.
class FeaturePipelineJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 30.seconds, attempts: 2

  def perform(feature_request_id)
    @request = FeatureRequest.find(feature_request_id)
    @notifier = SlackNotifier.new
    @run = FeatureRun.create!(feature_request: @request, status: "planning", started_at: Time.current)

    analyze_and_classify
    return if @request.clarification_needed?

    invoke_claude
    return if blocked_or_failed?

    if @run.claude_response&.dig("patch")
      execute_codegen
    else
      complete_plan_only
    end
  rescue => e
    handle_error(e)
  end

  private

  def analyze_and_classify
    @request.transition_to!("analyzing")
    @notifier.post_status(@request, "analyzing")

    audit!("request.analyzed", "system")

    spec = @request.to_feature_spec
    classification = RiskClassifier.classify(spec)

    @request.update!(
      risk_level: classification.risk_level,
      autonomy_mode: classification.autonomy_mode,
      clarification_needed: classification.clarification_needed
    )

    audit!("risk.classified", "system", payload: {
      risk_level: classification.risk_level,
      autonomy_mode: classification.autonomy_mode,
      reasons: classification.reasons
    })

    if classification.clarification_needed
      @request.transition_to!("clarification_requested")
      @notifier.request_clarification(@request, classification.reasons)
      @notifier.post_status(@request, "clarification_requested")
      @run.update!(status: "blocked", failure_reason: "Clarification needed: #{classification.reasons.join('; ')}")
      return
    end

    if classification.risk_level == "high" && @request.autonomy_mode != "plan_only"
      @request.update!(autonomy_mode: "plan_only")
    end
  end

  def invoke_claude
    @request.transition_to!("implementation_in_progress")
    @notifier.post_status(@request, "implementation_in_progress")

    spec = @request.to_feature_spec
    policy = RepoPolicy.for_repo(@request.target_repo)

    audit!("claude.invoked", "system", payload: { mode: @request.autonomy_mode })

    response = ClaudeService.invoke(
      feature_spec: spec,
      mode: @request.autonomy_mode,
      repo_policy: policy
    )

    @run.update!(
      claude_prompt: response[:prompt],
      claude_response: response[:parsed],
      status: response.dig(:parsed, "patch") ? "codegen" : "planning"
    )

    audit!("claude.responded", "claude", payload: {
      has_patch: response.dig(:parsed, "patch").present?,
      files_count: response.dig(:parsed, "files_to_change")&.length || 0
    })

    # Check if Claude returned clarification questions instead
    if response.dig(:parsed, "clarification_questions")&.any?
      questions = response[:parsed]["clarification_questions"]
      @request.transition_to!("clarification_requested", clarification_needed: true)
      @notifier.request_clarification(@request, questions)
      @run.update!(status: "blocked", failure_reason: "Claude requested clarification")
    end
  end

  def blocked_or_failed?
    @run.status.in?(%w[blocked failed])
  end

  def execute_codegen
    policy = RepoPolicy.for_repo(@request.target_repo)

    # Check guardrails before touching any code
    guardrails = ValidationService.check_guardrails({ parsed: @run.claude_response }, policy)

    unless guardrails[:passed]
      @run.fail!("Guardrail violations: #{guardrails[:violations].join('; ')}")
      @request.transition_to!("blocked")
      @notifier.notify_failure(feature_request: @request, feature_run: @run, reason: guardrails[:violations].join("; "))
      return
    end

    github = GithubService.new
    org = policy&.github_org || ENV.fetch("GITHUB_DEFAULT_ORG", "straubventures")
    default_branch = policy&.default_branch || "main"
    slug = @request.display_id.downcase.tr(" ", "-")
    branch_name = "ai/#{slug}-#{@request.title.parameterize.truncate(40, omission: '')}"

    # Clone, branch, patch, validate, PR
    repo_dir = github.prepare_repo(org, @request.target_repo, default_branch)
    github.create_branch(repo_dir, branch_name, default_branch)
    github.apply_patch(repo_dir, @run.claude_response["patch"])

    # Validate
    @request.transition_to!("tests_running")
    @notifier.post_status(@request, "tests_running")
    audit!("validation.started", "system")

    validation = ValidationService.validate(repo_dir, policy)
    @run.update!(validation_output: validation.to_h)

    unless validation.passed
      @run.fail!("Validation failed")
      @request.transition_to!("validation_failed")
      @notifier.post_status(@request, "validation_failed", "See run #{@run.id} for details")
      @notifier.notify_failure(feature_request: @request, feature_run: @run, reason: "Validation failed")
      audit!("validation.failed", "system", payload: validation.details)
      return
    end

    audit!("validation.passed", "system")

    # Commit and create PR
    commit_sha = github.commit_and_push(
      repo_dir, branch_name,
      "[#{@request.display_id}] #{@request.title}\n\nAuto-generated by Slack Feature Pipeline"
    )

    pr_body = GithubService.build_pr_body(
      feature_request: @request,
      claude_response: { parsed: @run.claude_response },
      validation_output: validation.to_h
    )

    pr = github.create_pull_request(
      org: org, repo: @request.target_repo,
      branch: branch_name, default_branch: default_branch,
      title: "[#{@request.display_id}] #{@request.title}",
      body: pr_body
    )

    files_changed = (@run.claude_response["files_to_change"] || []).length
    @run.complete!(
      status: "pr_created", branch_name: branch_name,
      commit_sha: commit_sha, pr_number: pr[:number],
      pr_url: pr[:url], files_changed: files_changed
    )

    @request.transition_to!("pr_created")
    @notifier.post_status(@request, "pr_created", "<#{pr[:url]}|View PR ##{pr[:number]}>")
    @notifier.notify_pr_created(
      feature_request: @request,
      feature_run: @run,
      claude_response: { parsed: @run.claude_response }
    )

    audit!("pr.created", "github", payload: { pr_number: pr[:number], pr_url: pr[:url] })
    audit!("notification.sent", "system", payload: { type: "pr_created" })
  end

  def complete_plan_only
    @run.complete!(status: "planning")
    @request.transition_to!("pr_created") # plan delivered

    parsed = @run.claude_response || {}
    plan_text = (parsed["implementation_plan"] || []).each_with_index
      .map { |s, i| "#{i + 1}. #{s}" }.join("\n")

    @notifier.post_status(@request, "pr_created",
      "📋 *Plan generated (no code):*\n#{plan_text}\n\n*Assumptions:*\n#{(parsed["assumptions"] || []).map { |a| "• #{a}" }.join("\n")}")
  end

  def handle_error(error)
    Rails.logger.error("FeaturePipelineJob failed: #{error.message}\n#{error.backtrace&.first(5)&.join("\n")}")

    @run&.fail!(error.message)
    @request&.transition_to!("failed")
    @notifier&.notify_failure(feature_request: @request, feature_run: @run, reason: error.message)
    audit!("error.occurred", "system", payload: { error: error.message })
  end

  def audit!(event_type, actor_type, payload: {})
    AuditEvent.log!(
      event_type: event_type,
      actor_type: actor_type,
      feature_request: @request,
      feature_run: @run,
      payload: payload
    )
  end
end
