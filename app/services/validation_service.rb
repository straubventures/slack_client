# Runs lint, tests, and typechecks against a local repo checkout.
# Also validates Claude output against repo guardrails.
class ValidationService
  Result = Struct.new(:passed, :lint, :tests, :typecheck, :details, keyword_init: true)

  def self.validate(repo_dir, policy = nil)
    new(repo_dir, policy).validate
  end

  def self.check_guardrails(claude_response, policy)
    new(nil, policy).check_guardrails(claude_response)
  end

  def initialize(repo_dir, policy)
    @repo_dir = repo_dir
    @policy = policy || OpenStruct.new
  end

  def validate
    result = Result.new(passed: true, details: {})

    install_deps

    result.lint = run_check(@policy.lint_command, result, :lint)
    result.tests = run_check(@policy.test_command, result, :tests, timeout: 300)
    result.typecheck = run_check(@policy.typecheck_command, result, :typecheck)

    result
  end

  def check_guardrails(claude_response)
    violations = []
    needs_approval = []
    parsed = claude_response&.dig(:parsed) || {}
    files = parsed["files_to_change"] || []

    max_files = @policy.try(:max_files_changed) || ENV.fetch("MAX_FILES_CHANGED", 15).to_i
    if files.length > max_files
      violations << "Too many files changed: #{files.length} > #{max_files}"
    end

    forbidden_dirs = Array(@policy.try(:forbidden_directories))
    files.each do |file|
      forbidden_dirs.each do |dir|
        violations << "File in forbidden directory: #{file} (#{dir})" if file.start_with?(dir)
      end
    end

    forbidden_patterns = Array(@policy.try(:forbidden_file_patterns))
    files.each do |file|
      forbidden_patterns.each do |pattern|
        violations << "File matches forbidden pattern: #{file} (#{pattern})" if matches_pattern?(file, pattern)
      end
    end

    approval_patterns = Array(@policy.try(:approval_required_patterns))
    files.each do |file|
      approval_patterns.each do |pattern|
        needs_approval << "File requires approval: #{file} (#{pattern})" if matches_pattern?(file, pattern)
      end
    end

    { passed: violations.empty?, violations: violations, needs_approval: needs_approval }
  end

  private

  def install_deps
    run_command("bundle install --quiet", timeout: 120) rescue nil
  end

  def run_check(command, result, key, timeout: 60)
    return nil if command.blank?

    begin
      output = run_command(command, timeout: timeout)
      result.details[key] = output
      true
    rescue CommandError => e
      result.passed = false
      result.details[key] = e.message
      false
    end
  end

  def run_command(command, timeout: 60)
    Bundler.with_unbundled_env do
      output = nil
      status = nil

      Timeout.timeout(timeout) do
        output = `cd #{Shellwords.escape(@repo_dir)} && #{command} 2>&1`
        status = $?
      end

      raise CommandError, output unless status&.success?

      output
    end
  end

  def matches_pattern?(file_path, pattern)
    regex = pattern
      .gsub(".", "\\.")
      .gsub("**", "{{GLOBSTAR}}")
      .gsub("*", "[^/]*")
      .gsub("{{GLOBSTAR}}", ".*")
    file_path.match?(/\A#{regex}\z/)
  end

  class CommandError < StandardError; end
end
