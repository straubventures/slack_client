# Slack Feature Request Pipeline

A Slack-based feature intake and delivery system that converts structured feature requests into Claude-generated pull requests with automated checks and engineer notification.

## How It Works

1. User runs `/feature` in Slack, fills out a modal form
2. Request is persisted, risk-classified, and enqueued for processing
3. Claude analyzes the spec and produces a plan (and optionally a code patch)
4. If code is generated: clone repo, apply patch, run tests/lint, create PR
5. Nathan gets a Slack DM with the PR link and summary

## Tech Stack

- **Rails 8.1** (API-only) + **Puma**
- **Solid Queue** (MySQL-backed background jobs, no Redis)
- **MySQL 8.4** (Cloud SQL)
- **slack-ruby-client**, **Octokit**, **Anthropic** gem, **ruby-git**

## Local Setup

```bash
cp .env.example .env   # fill in your credentials
bundle install
rails db:create db:migrate db:seed
rails server -p 3002
```

Requires MySQL running locally (or via Cloud SQL proxy).

## Running Tests

```bash
bundle exec rspec
```

## Deployment

Deploys to GCP Cloud Run. See [docs/deployment.md](docs/deployment.md) for full instructions.

```bash
bin/deploy
```

## Architecture

See [docs/architecture.md](docs/architecture.md) for data model, service objects, API endpoints, risk classification, and autonomy modes.
