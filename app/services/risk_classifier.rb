# Classifies a feature spec by risk level and determines the autonomy mode.
class RiskClassifier
  HIGH_RISK_SIGNALS = %w[
    auth authentication authorization permission role
    billing payment stripe subscription charge
    migration migrate schema drop
    delete destroy purge
    infrastructure deploy docker kubernetes
    secret credential token password
    security encryption ssl cors
    cron queue
    webhook third-party
  ].freeze

  MEDIUM_RISK_SIGNALS = [
    "business logic", "workflow", "state machine", "state transition",
    "form", "user-facing", "validation",
    "query", "performance", "index",
    "email", "notification", "sms",
    "multi-file", "refactor"
  ].freeze

  LOW_RISK_SIGNALS = %w[
    copy text label typo wording
    documentation readme comment
    test spec assertion
    css style color font spacing
    report dashboard
  ].freeze

  Result = Struct.new(:risk_level, :autonomy_mode, :clarification_needed, :complete, :reasons, keyword_init: true)

  def self.classify(feature_spec)
    new(feature_spec).classify
  end

  def initialize(feature_spec)
    @spec = feature_spec
  end

  def classify
    text = corpus.downcase

    high = matching_signals(text, HIGH_RISK_SIGNALS)
    medium = matching_signals(text, MEDIUM_RISK_SIGNALS)

    risk_level, autonomy_mode, reasons = determine_risk(high, medium)
    complete, completeness_reasons = check_completeness

    reasons.concat(completeness_reasons)

    autonomy_mode = "plan_only" if @spec[:autonomy_level] == "plan_only"

    Result.new(
      risk_level: risk_level,
      autonomy_mode: autonomy_mode,
      clarification_needed: !complete,
      complete: complete,
      reasons: reasons
    )
  end

  private

  def corpus
    [
      @spec[:title],
      @spec[:business_goal],
      @spec[:user_story],
      *Array(@spec[:acceptance_criteria])
    ].compact.join(" ")
  end

  def matching_signals(text, signals)
    signals.select { |s| text.include?(s) }
  end

  def determine_risk(high, medium)
    if high.any?
      ["high", "plan_only", ["High-risk signals: #{high.join(', ')}"] ]
    elsif medium.any?
      ["medium", "plan_then_code", ["Medium-risk signals: #{medium.join(', ')}"] ]
    else
      ["low", "autonomous_bounded", []]
    end
  end

  def check_completeness
    reasons = []
    criteria = Array(@spec[:acceptance_criteria])
    story = @spec[:user_story].to_s.strip

    reasons << "Missing acceptance criteria" if criteria.empty?
    reasons << "Missing or insufficient user story" if story.length < 10

    [reasons.empty?, reasons]
  end
end
