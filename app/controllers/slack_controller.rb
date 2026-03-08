# Handles Slack slash commands and interaction payloads (modal submissions).
class SlackController < ApplicationController
  skip_before_action :verify_authenticity_token, raise: false
  before_action :verify_slack_signature

  # POST /slack/commands — handles /feature slash command
  def commands
    case params[:command]
    when "/feature"
      open_feature_modal(params[:trigger_id], params[:channel_id])
      head :ok
    else
      render json: { text: "Unknown command" }, status: :ok
    end
  end

  # POST /slack/interactions — handles modal submissions
  def interactions
    payload = JSON.parse(params[:payload])

    case payload["type"]
    when "view_submission"
      handle_view_submission(payload)
    end

    head :ok
  end

  private

  def verify_slack_signature
    signing_secret = ENV["SLACK_SIGNING_SECRET"]
    return if signing_secret.blank? && Rails.env.development?

    timestamp = request.headers["X-Slack-Request-Timestamp"]
    body = request.body.read
    request.body.rewind

    if (Time.now.to_i - timestamp.to_i).abs > 300
      render json: { error: "Request too old" }, status: :unauthorized
      return
    end

    sig_basestring = "v0:#{timestamp}:#{body}"
    my_signature = "v0=#{OpenSSL::HMAC.hexdigest("SHA256", signing_secret.to_s, sig_basestring)}"

    unless ActiveSupport::SecurityUtils.secure_compare(my_signature, request.headers["X-Slack-Signature"].to_s)
      render json: { error: "Invalid signature" }, status: :unauthorized
    end
  end

  def open_feature_modal(trigger_id, channel_id)
    client = Slack::Web::Client.new(token: ENV.fetch("SLACK_BOT_TOKEN"))
    client.views_open(
      trigger_id: trigger_id,
      view: feature_modal(channel_id)
    )
  end

  def handle_view_submission(payload)
    attrs = RequestNormalizer.from_slack(payload)
    channel_id = payload.dig("view", "private_metadata")

    # Post initial thread message
    thread_ts = nil
    if channel_id.present?
      client = Slack::Web::Client.new(token: ENV.fetch("SLACK_BOT_TOKEN"))
      result = client.chat_postMessage(
        channel: channel_id,
        text: "📥 New feature request: *#{attrs[:title]}*\nSubmitted by <@#{attrs[:requester_slack_id]}>"
      )
      thread_ts = result["ts"]
    end

    # Persist
    feature_request = FeatureRequest.create!(
      **attrs,
      slack_channel_id: channel_id,
      slack_thread_ts: thread_ts
    )

    AuditEvent.log!(
      event_type: "request.received",
      actor_type: "slack_user",
      feature_request: feature_request,
      actor_id: attrs[:requester_slack_id],
      payload: { title: attrs[:title], priority: attrs[:priority] }
    )

    # Enqueue for async processing
    FeaturePipelineJob.perform_later(feature_request.id)
  end

  def feature_modal(channel_id)
    {
      type: "modal",
      callback_id: "feature_request_modal",
      private_metadata: channel_id.to_s,
      title: { type: "plain_text", text: "Feature Request" },
      submit: { type: "plain_text", text: "Submit" },
      close: { type: "plain_text", text: "Cancel" },
      blocks: [
        input_block("title_block", "feature_title", "Feature Title",
                    placeholder: "Short, descriptive title"),
        input_block("business_block", "business_goal", "Business Problem",
                    multiline: true, placeholder: "What business problem does this solve?"),
        input_block("story_block", "user_story", "User Story",
                    multiline: true, placeholder: "As a [role], I want [goal] so that [benefit]"),
        input_block("criteria_block", "acceptance_criteria", "Acceptance Criteria",
                    multiline: true, placeholder: "One criterion per line:\n- Criterion 1\n- Criterion 2"),
        select_block("priority_block", "priority", "Priority", [
          { text: "Low", value: "low" },
          { text: "Medium", value: "medium" },
          { text: "High", value: "high" },
          { text: "Critical", value: "critical" }
        ], initial: "medium"),
        input_block("repo_block", "target_repo", "Target Repository",
                    placeholder: "e.g. awsom_student"),
        input_block("service_block", "target_service", "Target Service (optional)",
                    optional: true, placeholder: "e.g. server, frontend"),
        input_block("links_block", "links", "Relevant Links (optional)",
                    optional: true, multiline: true, placeholder: "One URL per line"),
        select_block("autonomy_block", "autonomy", "Allow Autonomous Implementation?", [
          { text: "Yes — auto-implement if safe", value: "yes" },
          { text: "No — plan only", value: "no" }
        ], initial: "no")
      ]
    }
  end

  def input_block(block_id, action_id, label, multiline: false, optional: false, placeholder: nil)
    block = {
      type: "input",
      block_id: block_id,
      optional: optional,
      label: { type: "plain_text", text: label },
      element: {
        type: "plain_text_input",
        action_id: action_id,
        multiline: multiline
      }
    }
    block[:element][:placeholder] = { type: "plain_text", text: placeholder } if placeholder
    block
  end

  def select_block(block_id, action_id, label, options, initial: nil)
    opts = options.map do |o|
      { text: { type: "plain_text", text: o[:text] }, value: o[:value] }
    end

    block = {
      type: "input",
      block_id: block_id,
      label: { type: "plain_text", text: label },
      element: {
        type: "static_select",
        action_id: action_id,
        options: opts
      }
    }

    if initial
      block[:element][:initial_option] = opts.find { |o| o[:value] == initial }
    end

    block
  end
end
