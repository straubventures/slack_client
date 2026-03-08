class CreateFeatureRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :feature_requests do |t|
      t.string  :display_id, null: false, index: { unique: true }
      t.string  :source, null: false, default: "slack"
      t.string  :requester_name, null: false
      t.string  :requester_slack_id, null: false
      t.string  :title, null: false
      t.text    :business_goal
      t.text    :user_story
      t.json    :acceptance_criteria
      t.string  :priority, default: "medium"
      t.string  :target_repo, null: false
      t.string  :target_service
      t.json    :links
      t.boolean :autonomy_requested, default: false
      t.string  :status, null: false, default: "received"
      t.string  :risk_level
      t.string  :autonomy_mode
      t.boolean :clarification_needed, default: false
      t.string  :slack_channel_id
      t.string  :slack_thread_ts

      t.timestamps
    end

    add_index :feature_requests, :status
    add_index :feature_requests, :requester_slack_id
  end
end
