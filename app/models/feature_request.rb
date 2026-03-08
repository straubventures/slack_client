class FeatureRequest < ApplicationRecord
  has_many :feature_runs, dependent: :destroy
  has_many :audit_events, dependent: :nullify

  STATUSES = %w[
    received analyzing clarification_requested
    implementation_in_progress tests_running
    pr_created validation_failed blocked failed
  ].freeze

  PRIORITIES = %w[low medium high critical].freeze
  RISK_LEVELS = %w[low medium high].freeze
  AUTONOMY_MODES = %w[plan_only plan_then_code autonomous_bounded].freeze

  validates :title, presence: true
  validates :requester_name, presence: true
  validates :requester_slack_id, presence: true
  validates :target_repo, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :priority, inclusion: { in: PRIORITIES }
  validates :risk_level, inclusion: { in: RISK_LEVELS }, allow_nil: true
  validates :autonomy_mode, inclusion: { in: AUTONOMY_MODES }, allow_nil: true

  before_create :assign_display_id

  scope :pending, -> { where(status: "received") }
  scope :active, -> { where.not(status: %w[pr_created failed]) }

  def latest_run
    feature_runs.order(created_at: :desc).first
  end

  def transition_to!(new_status, attrs = {})
    update!(status: new_status, **attrs)
  end

  def to_feature_spec
    {
      id: display_id,
      requester: requester_name,
      source: source,
      repo: target_repo,
      title: title,
      business_goal: business_goal,
      user_story: user_story,
      acceptance_criteria: acceptance_criteria || [],
      priority: priority,
      autonomy_level: autonomy_mode || "plan_only",
      links: links || []
    }
  end

  private

  def assign_display_id
    max_num = self.class
      .where("display_id LIKE 'FEAT-%'")
      .pluck(:display_id)
      .map { |id| id.delete_prefix("FEAT-").to_i }
      .max || 0
    self.display_id = format("FEAT-%03d", max_num + 1)
  end
end
