class AuditEvent < ApplicationRecord
  belongs_to :feature_request, optional: true
  belongs_to :feature_run, optional: true

  ACTOR_TYPES = %w[system slack_user claude github].freeze

  validates :event_type, presence: true
  validates :actor_type, inclusion: { in: ACTOR_TYPES }

  scope :for_request, ->(request_id) { where(feature_request_id: request_id).order(:created_at) }
  scope :for_run, ->(run_id) { where(feature_run_id: run_id).order(:created_at) }

  def self.log!(event_type:, actor_type:, feature_request: nil, feature_run: nil, actor_id: nil, payload: {})
    create!(
      event_type: event_type,
      actor_type: actor_type,
      feature_request: feature_request,
      feature_run: feature_run,
      actor_id: actor_id,
      payload: payload
    )
  end
end
