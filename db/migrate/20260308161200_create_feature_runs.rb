class CreateFeatureRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :feature_runs do |t|
      t.references :feature_request, null: false, foreign_key: true
      t.string  :status, null: false, default: "pending"
      t.string  :branch_name
      t.string  :commit_sha
      t.integer :pr_number
      t.string  :pr_url
      t.text    :claude_prompt, size: :long
      t.json    :claude_response
      t.json    :validation_output
      t.text    :failure_reason
      t.integer :files_changed, default: 0
      t.integer :lines_changed, default: 0
      t.datetime :started_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :feature_runs, :status
  end
end
