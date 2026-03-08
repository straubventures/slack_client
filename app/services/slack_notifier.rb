# Sends Slack notifications: thread updates, DMs to Nathan, clarification requests.
class SlackNotifier
  STATUS_EMOJI = {
    "received" => "📥", "analyzing" => "🔍",
    "clarification_requested" => "🤔",
    "implementation_in_progress" => "⚙️", "tests_running" => "🧪",
    "pr_created" => "✅", "validation_failed" => "❌",
    "blocked" => "🚫", "failed" => "💥"
  }.freeze

  STATUS_LABELS = {
    "received" => "Feature request received",
    "analyzing" => "Analyzing request and classifying risk",
    "clarification_requested" => "Clarification needed before proceeding",
    "implementation_in_progress" => "Claude is implementing the feature",
    "tests_running" => "Running validation pipeline",
    "pr_created" => "Pull request created and ready for review",
    "validation_failed" => "Validation pipeline failed",
    "blocked" => "Blocked — requires human approval",
    "failed" => "Pipeline failed"
  }.freeze

  def initialize(client = nil)
    @client = client || build_client
  end

  # Post a status update to a Slack thread.
  def post_status(feature_request, status, details = "")
    return unless feature_request.slack_channel_id && feature_request.slack_thread_ts

    emoji = STATUS_EMOJI[status] || "📋"
    label = STATUS_LABELS[status] || status
    text = "#{emoji} *#{feature_request.display_id}*: #{label}"
    text += "\n#{details}" if details.present?

    post_message(
      channel: feature_request.slack_channel_id,
      thread_ts: feature_request.slack_thread_ts,
      text: text
    )
  end

  # Send Nathan a DM when a PR is created.
  def notify_pr_created(feature_request:, feature_run:, claude_response:)
    nathan_id = ENV["NATHAN_SLACK_USER_ID"]
    return Rails.logger.warn("NATHAN_SLACK_USER_ID not set") unless nathan_id

    parsed = claude_response&.dig(:parsed) || {}

    post_message(
      channel: nathan_id,
      text: "✅ PR Ready: #{feature_request.display_id} — #{feature_request.title}",
      blocks: pr_notification_blocks(feature_request, feature_run, parsed)
    )
  end

  # Send Nathan a DM about a failure.
  def notify_failure(feature_request:, feature_run:, reason:)
    nathan_id = ENV["NATHAN_SLACK_USER_ID"]
    return unless nathan_id

    post_message(
      channel: nathan_id,
      text: "❌ Pipeline failed: #{feature_request.display_id} — #{reason}",
      blocks: failure_blocks(feature_request, feature_run, reason)
    )
  end

  # Post clarification questions to the Slack thread.
  def request_clarification(feature_request, questions)
    return unless feature_request.slack_channel_id && feature_request.slack_thread_ts

    question_list = questions.each_with_index.map { |q, i| "#{i + 1}. #{q}" }.join("\n")
    text = "🤔 *#{feature_request.display_id}*: Clarification needed\n\n#{question_list}\n\nPlease reply in this thread."

    post_message(
      channel: feature_request.slack_channel_id,
      thread_ts: feature_request.slack_thread_ts,
      text: text
    )
  end

  private

  def build_client
    Slack::Web::Client.new(token: ENV.fetch("SLACK_BOT_TOKEN"))
  end

  def post_message(**args)
    @client.chat_postMessage(**args)
  rescue Slack::Web::Api::Errors::SlackError => e
    Rails.logger.error("SlackNotifier: #{e.message}")
  end

  def pr_notification_blocks(fr, run, parsed)
    [
      { type: "header", text: { type: "plain_text", text: "✅ PR Ready: #{fr.display_id}" } },
      {
        type: "section",
        fields: [
          { type: "mrkdwn", text: "*Requester:*\n#{fr.requester_name}" },
          { type: "mrkdwn", text: "*Repo:*\n#{fr.target_repo}" },
          { type: "mrkdwn", text: "*Branch:*\n`#{run.branch_name}`" },
          { type: "mrkdwn", text: "*PR:*\n<#{run.pr_url}|##{run.pr_number}>" }
        ]
      },
      {
        type: "section",
        fields: [
          { type: "mrkdwn", text: "*Confidence:*\n#{fr.risk_level}" },
          { type: "mrkdwn", text: "*Files changed:*\n#{run.files_changed}" },
          { type: "mrkdwn", text: "*Tests:*\n#{run.validation_output&.dig("tests") ? "passed ✅" : "not run"}" },
          { type: "mrkdwn", text: "*Priority:*\n#{fr.priority}" }
        ]
      },
      {
        type: "section",
        text: { type: "mrkdwn", text: "*Summary:*\n#{parsed["summary"] || "No summary"}" }
      },
      *(parsed["assumptions"]&.any? ? [{
        type: "section",
        text: { type: "mrkdwn", text: "*Assumptions:*\n#{parsed["assumptions"].map { |a| "• #{a}" }.join("\n")}" }
      }] : []),
      {
        type: "actions",
        elements: [
          { type: "button", text: { type: "plain_text", text: "View PR" }, url: run.pr_url, style: "primary" }
        ]
      }
    ]
  end

  def failure_blocks(fr, run, reason)
    blocks = [
      { type: "header", text: { type: "plain_text", text: "❌ Pipeline Failed: #{fr.display_id}" } },
      {
        type: "section",
        fields: [
          { type: "mrkdwn", text: "*Request:*\n#{fr.title}" },
          { type: "mrkdwn", text: "*Requester:*\n#{fr.requester_name}" },
          { type: "mrkdwn", text: "*Stage:*\n#{run&.status || "unknown"}" },
          { type: "mrkdwn", text: "*Repo:*\n#{fr.target_repo}" }
        ]
      },
      { type: "section", text: { type: "mrkdwn", text: "*Failure Reason:*\n```#{reason}```" } }
    ]

    if run&.branch_name
      blocks << { type: "section", text: { type: "mrkdwn", text: "*Branch:*\n`#{run.branch_name}`" } }
    end

    blocks
  end
end
