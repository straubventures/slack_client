# Slack Feature Request Pipeline — Architecture

## Overview

A Slack-based feature intake and delivery workflow that converts structured
feature requests into Claude-generated pull requests with automated checks
and engineer notification.

## System Architecture

```
┌──────────────┐     ┌──────────────────────┐     ┌─────────────────┐
│   Slack App  │────▶│  Rails Orchestrator  │────▶│  Claude API     │
│  /feature    │     │  (Puma + Solid Queue)│     │  (Anthropic)    │
│  Modal Form  │◀────│                      │◀────│                 │
└──────────────┘     │  ┌────────────────┐  │     └─────────────────┘
                     │  │  MySQL 8.4     │  │
                     │  │  (Cloud SQL)   │  │     ┌─────────────────┐
                     │  │  (shared inst) │  │────▶│  GitHub API     │
                     │  └────────────────┘  │     │  (Octokit)      │
                     │                      │     │  Branch + PR    │
                     │  No Redis needed —   │     └─────────────────┘
                     │  Solid Queue uses DB │
                     └──────────────────────┘
```

## Tech Stack

| Component       | Technology                          |
|-----------------|-------------------------------------|
| Web Server      | Rails 8.1 (API mode) + Puma         |
| Job Queue       | Solid Queue (MySQL-backed, no Redis)|
| Database        | MySQL 8.4 (shared Cloud SQL)        |
| Slack SDK       | slack-ruby-client                   |
| GitHub          | Octokit                             |
| Claude API      | anthropic gem                       |
| Git Operations  | git gem (ruby-git)                  |

## Data Model

### FeatureRequest (auto-increment PK)
- display_id (FEAT-001), source, requester info
- title, business_goal, user_story, acceptance_criteria (json)
- priority, target_repo, target_service, links (json)
- autonomy_requested, status, risk_level, autonomy_mode
- clarification_needed, slack_channel_id, slack_thread_ts

### FeatureRun (auto-increment PK)
- feature_request_id (FK), status, branch_name, commit_sha
- pr_number, pr_url, claude_prompt, claude_response (json)
- validation_output (json), failure_reason
- files_changed, lines_changed, started_at, completed_at

### AuditEvent (auto-increment PK)
- feature_request_id, feature_run_id, event_type
- actor_type (system|slack_user|claude|github), actor_id, payload (json)

### RepoPolicy (auto-increment PK)
- repo_name (unique), github_org, default_branch
- allowed/forbidden directories (json), forbidden_file_patterns (json)
- approval_required_patterns (json)
- test/lint/typecheck commands, max_files/lines_changed, active

## Service Objects

| Service              | Responsibility                                              |
|----------------------|-------------------------------------------------------------|
| RequestNormalizer    | Transform Slack payloads into structured FeatureRequest attrs|
| RiskClassifier       | Classify risk (low/medium/high), determine autonomy mode    |
| ClaudeService        | Invoke Claude with structured spec, parse structured output |
| GithubService        | Clone repos, branch, apply patches, create PRs             |
| ValidationService    | Run lint/test/typecheck, check guardrails                   |
| SlackNotifier        | Thread updates, DMs to Nathan, clarification requests       |

## Event Lifecycle

```
received → analyzing → [clarification_requested] → implementation_in_progress
    → tests_running → [pr_created | validation_failed | blocked | failed]
```

## Autonomy Modes

| Mode                | Behavior                                                    |
|---------------------|-------------------------------------------------------------|
| plan_only           | Claude produces plan only, no code                          |
| plan_then_code      | Claude plans; if safe, also generates patch                 |
| autonomous_bounded  | Claude generates plan + patch for low-risk requests         |

## Risk Classification

| Level  | Signals                                | Action              |
|--------|----------------------------------------|----------------------|
| High   | auth, billing, migration, secrets, etc | Plan only, no code   |
| Medium | business logic, forms, queries, etc    | Plan then code       |
| Low    | copy, tests, docs, styling, reports    | Autonomous bounded   |

## Safety Guardrails

- Max files changed (default 15) / max lines changed (default 600)
- Forbidden directories and file patterns per repo
- Approval-required patterns (e.g. migrations/*)
- All Claude prompts and outputs logged in audit_events
- Slack signature verification on all webhooks
- No secrets, auth, billing, or infra changes without explicit approval

## API Endpoints

| Method | Path                                        | Description                |
|--------|---------------------------------------------|----------------------------|
| POST   | /slack/commands                              | Slack slash commands       |
| POST   | /slack/interactions                          | Modal submissions          |
| GET    | /api/feature_requests                        | List requests              |
| GET    | /api/feature_requests/:id                    | Show request + runs        |
| GET    | /api/feature_requests/:id/feature_runs       | List runs                  |
| GET    | /api/feature_requests/:id/audit_events       | Audit trail                |
| CRUD   | /api/repo_policies                           | Manage repo policies       |
| GET    | /up                                          | Health check               |
| —      | (Solid Queue jobs visible in MySQL tables)    | Job monitoring             |

## Setup

1. Copy `.env.example` to `.env` and fill in credentials
2. `bundle install`
3. `rails db:create db:migrate db:seed`
4. `rails server -p 3002` (Puma + Solid Queue worker) (web)
7. Configure Slack app slash command URL: `https://your-host/slack/commands`
8. Configure Slack app interactivity URL: `https://your-host/slack/interactions`

## Phases

### Phase 1 (current): Intake + Plan Generation
- Slack modal, request storage, risk classification, Claude plan-only mode, thread updates

### Phase 2: Controlled Codegen
- Repo checkout, Claude patch generation, branch + PR, validation, Nathan notification

### Phase 3: Approval Workflows
- Plan approval buttons, risk-based pauses, repo policy enforcement, escalation
