class CreateAuditEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_events do |t|
      t.references :feature_request, foreign_key: true, null: true
      t.references :feature_run, foreign_key: true, null: true
      t.string  :event_type, null: false
      t.string  :actor_type, null: false
      t.string  :actor_id
      t.json    :payload

      t.datetime :created_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
    end

    add_index :audit_events, :event_type
    add_index :audit_events, :created_at
  end
end
