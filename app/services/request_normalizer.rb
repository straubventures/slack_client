# Transforms Slack modal submissions into normalized FeatureRequest attributes.
class RequestNormalizer
  def self.from_slack(payload)
    new(payload).normalize
  end

  def initialize(payload)
    @payload = payload
    @values = payload.dig("view", "state", "values") || {}
    @user = payload["user"] || {}
  end

  def normalize
    {
      source: "slack",
      requester_name: @user["name"] || @user["username"] || "Unknown",
      requester_slack_id: @user["id"],
      title: text_value("title_block", "feature_title"),
      business_goal: text_value("business_block", "business_goal"),
      user_story: text_value("story_block", "user_story"),
      acceptance_criteria: parse_multiline(text_value("criteria_block", "acceptance_criteria")),
      priority: selected_value("priority_block", "priority") || "medium",
      target_repo: text_value("repo_block", "target_repo"),
      target_service: text_value("service_block", "target_service").presence,
      links: parse_links(text_value("links_block", "links")),
      autonomy_requested: selected_value("autonomy_block", "autonomy") == "yes",
      status: "received"
    }
  end

  private

  def text_value(block_id, action_id)
    @values.dig(block_id, action_id, "value").to_s.strip
  end

  def selected_value(block_id, action_id)
    @values.dig(block_id, action_id, "selected_option", "value")
  end

  def parse_multiline(text)
    return [] if text.blank?

    text.split("\n")
        .map { |line| line.sub(/\A[-•*]\s*/, "").strip }
        .reject(&:blank?)
  end

  def parse_links(text)
    parse_multiline(text).select { |l| l.start_with?("http") }
  end
end
