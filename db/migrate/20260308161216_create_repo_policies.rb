class CreateRepoPolicies < ActiveRecord::Migration[8.1]
  def change
    create_table :repo_policies do |t|
      t.string  :repo_name, null: false, index: { unique: true }
      t.string  :github_org, null: false
      t.string  :default_branch, default: "main"
      t.json    :allowed_directories
      t.json    :forbidden_directories
      t.json    :forbidden_file_patterns
      t.json    :approval_required_patterns
      t.string  :test_command, default: "bundle exec rspec"
      t.string  :lint_command, default: "bundle exec rubocop"
      t.string  :typecheck_command
      t.integer :max_files_changed, default: 15
      t.integer :max_lines_changed, default: 600
      t.boolean :active, default: true

      t.timestamps
    end
  end
end
