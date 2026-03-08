# Invokes Claude to analyze and/or implement a feature request.
# Returns structured JSON with plan, files, assumptions, risk, and optional patch.
class ClaudeService
  SYSTEM_PROMPT = <<~PROMPT
    You are a repo-aware implementation agent. You receive structured feature specs
    and produce structured implementation output. You are NOT a brainstorming assistant.

    STRICT RULES:
    - Implement the smallest viable change that satisfies all acceptance criteria
    - Never refactor unrelated code
    - Never change infrastructure, auth, permissions, billing, secrets, or config unless explicitly requested
    - Never add migrations without explicit approval
    - Always add tests for behavior changes
    - If requirements are incomplete, return clarification questions instead of code
    - Output must be valid JSON matching the required schema
    - List all assumptions explicitly
    - Respect forbidden scope boundaries from the repo policy

    OUTPUT SCHEMA (return valid JSON):
    {
      "summary": "1-2 sentence description of changes",
      "implementation_plan": ["ordered steps"],
      "files_to_change": ["file paths"],
      "assumptions": ["assumptions made"],
      "open_questions": ["questions if requirements are unclear"],
      "risk_level": "low | medium | high",
      "requires_human_approval": true/false,
      "patch": "unified diff if generating code, null if plan-only",
      "test_files": ["test file paths affected"]
    }

    If you cannot proceed safely, return:
    {
      "summary": "Clarification needed",
      "clarification_questions": ["questions to ask"],
      "open_questions": [],
      "risk_level": "string",
      "requires_human_approval": true,
      "patch": null
    }
  PROMPT

  def self.invoke(feature_spec:, mode:, repo_policy: nil, repo_context: nil)
    new.invoke(
      feature_spec: feature_spec,
      mode: mode,
      repo_policy: repo_policy,
      repo_context: repo_context
    )
  end

  def invoke(feature_spec:, mode:, repo_policy: nil, repo_context: nil)
    user_prompt = build_prompt(feature_spec, mode, repo_policy, repo_context)

    client = Anthropic::Client.new
    response = client.messages.create(
      model: "claude-sonnet-4-20250514",
      max_tokens: 8192,
      system: SYSTEM_PROMPT,
      messages: [{ role: "user", content: user_prompt }]
    )

    raw_text = response.content
      .select { |block| block["type"] == "text" }
      .map { |block| block["text"] }
      .join

    {
      raw: raw_text,
      parsed: extract_json(raw_text),
      prompt: user_prompt
    }
  end

  private

  def build_prompt(spec, mode, policy, context)
    <<~PROMPT
      ## Feature Spec
      #{JSON.pretty_generate(spec)}

      ## Mode
      #{mode_instruction(mode)}

      ## Repo Policy
      #{format_policy(policy)}

      ## Repo Context
      #{context || "No additional context provided."}

      ## Instructions
      Analyze this feature request and produce your output as valid JSON matching the output schema.
      #{"Generate a plan ONLY. Do NOT produce a patch." if mode == "plan_only"}
      #{"Generate both a plan AND a unified diff patch implementing the change." if mode == "autonomous_bounded"}
      #{"Generate a plan. If straightforward and low-risk, also generate a patch." if mode == "plan_then_code"}
    PROMPT
  end

  def mode_instruction(mode)
    case mode
    when "plan_only"
      "PLAN ONLY mode. Produce an implementation plan, files to change, assumptions, and risk assessment. Do NOT produce code."
    when "plan_then_code"
      "PLAN THEN CODE mode. Produce a plan first. If the change is straightforward, also produce a patch."
    when "autonomous_bounded"
      "AUTONOMOUS BOUNDED mode. Produce both a plan and the actual code patch as a unified diff."
    else
      "PLAN ONLY mode."
    end
  end

  def format_policy(policy)
    return "No repo policy defined. Use safe defaults." unless policy

    [
      "Repo: #{policy.repo_name}",
      "Allowed directories: #{policy.allowed_directories.to_json}",
      "Forbidden directories: #{policy.forbidden_directories.to_json}",
      "Forbidden file patterns: #{policy.forbidden_file_patterns.to_json}",
      "Approval-required patterns: #{policy.approval_required_patterns.to_json}",
      "Max files: #{policy.max_files_changed}",
      "Max lines: #{policy.max_lines_changed}"
    ].join("\n")
  end

  def extract_json(text)
    # Try direct parse
    JSON.parse(text)
  rescue JSON::ParserError
    # Try extracting from code fence
    if (match = text.match(/```(?:json)?\s*\n?(.*?)\n?```/m))
      JSON.parse(match[1])
    end
  rescue JSON::ParserError
    Rails.logger.warn("ClaudeService: failed to parse response as JSON")
    nil
  end
end
