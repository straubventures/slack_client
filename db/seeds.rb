# Seed a default repo policy for awsom_student
RepoPolicy.find_or_create_by!(repo_name: "awsom_student") do |p|
  p.github_org = "straubventures"
  p.default_branch = "main"
  p.allowed_directories = []
  p.forbidden_directories = ["ios/", "android/", ".github/"]
  p.forbidden_file_patterns = ["*.env", "*.pem", "*.key", "Dockerfile", "docker-compose.yaml"]
  p.approval_required_patterns = ["server/migrations/*", "server/knexfile.js", "app.json"]
  p.test_command = "cd server && npm test"
  p.lint_command = "npm run lint"
  p.typecheck_command = nil
  p.max_files_changed = 15
  p.max_lines_changed = 600
end

puts "Seeded repo policy for awsom_student"
