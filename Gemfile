source "https://rubygems.org"

gem "rails", "~> 8.1.2"
gem "mysql2", "~> 0.5"
gem "puma", ">= 5.0"
gem "solid_queue", "~> 1.1"
gem "tzinfo-data", platforms: %i[windows jruby]
gem "bootsnap", require: false

# Slack
gem "slack-ruby-client", "~> 2.0"

# GitHub
gem "octokit", "~> 9.0"

# Claude / Anthropic
gem "anthropic", "~> 0.3"

# Git operations
gem "git", "~> 2.0"

# HTTP
gem "faraday", "~> 2.0"

group :development, :test do
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"
  gem "bundler-audit", require: false
  gem "rspec-rails", "~> 7.0"
  gem "factory_bot_rails", "~> 6.0"
  gem "webmock", "~> 3.0"
end

group :test do
  gem "shoulda-matchers", "~> 6.0"
  gem "database_cleaner-active_record", "~> 2.0"
end
