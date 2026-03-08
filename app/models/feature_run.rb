class FeatureRun < ApplicationRecord
  belongs_to :feature_request
  has_many :audit_events, dependent: :nullify

  STATUSES = %w[pending planning codegen validating pr_created failed blocked].freeze

  validates :status, inclusion: { in: STATUSES }

  scope :latest_for, ->(request_id) {
    where(feature_request_id: request_id).order(created_at: :desc).limit(1)
  }

  def complete!(attrs = {})
    update!(completed_at: Time.current, **attrs)
  end

  def fail!(reason)
    update!(status: "failed", failure_reason: reason, completed_at: Time.current)
  end
end
