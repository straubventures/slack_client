# Deployment Guide — GCP Cloud Run

## Architecture

```
┌─────────────┐     ┌─────────────────────────────┐
│  Slack API  │────▶│  Cloud Run: slack-pipeline   │
└─────────────┘     │  (Puma + Solid Queue worker) │
                    └──────────────┬────────────────┘
                                   │
                    ┌──────────────▼────────────────┐
                    │  Cloud SQL: awsom-student-db   │
                    │  (MySQL 8.4 — shared instance) │
                    │  DB: slack_feature_pipeline    │
                    └────────────────────────────────┘
```

**Single Cloud Run service** runs both Puma (web) and Solid Queue (background jobs).
No Redis needed — Solid Queue uses MySQL as its job backend.

Uses the **existing `awsom-student-db` Cloud SQL instance** with a new database.

## Cost

| Service | ~Monthly |
|---------|----------|
| Cloud Run (1 service, low traffic) | $0-10 |
| Cloud SQL (shared — already paid for) | $0 |
| **Total** | **~$0-10/mo** |

## Prerequisites

### 1. Create database on existing Cloud SQL instance

```bash
cloud-sql-proxy awsomapp-479523:us-central1:awsom-student-db --port 3306 &

mysql -h 127.0.0.1 -u awsom -p -e "CREATE DATABASE slack_feature_pipeline CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"

pkill cloud-sql-proxy
```

### 2. Store new secrets in Secret Manager

```bash
echo -n "xoxb-your-token" | gcloud secrets create SLACK_BOT_TOKEN --data-file=- --replication-policy=automatic
echo -n "your-signing-secret" | gcloud secrets create SLACK_SIGNING_SECRET --data-file=- --replication-policy=automatic
echo -n "ghp_your-token" | gcloud secrets create SLACK_PIPELINE_GITHUB_TOKEN --data-file=- --replication-policy=automatic
echo -n "U0000000000" | gcloud secrets create NATHAN_SLACK_USER_ID --data-file=- --replication-policy=automatic

ruby -rsecurerandom -e "print SecureRandom.hex(64)" \
  | gcloud secrets create SLACK_PIPELINE_SECRET_KEY_BASE --data-file=- --replication-policy=automatic

SA="606685395654-compute@developer.gserviceaccount.com"
for secret in SLACK_BOT_TOKEN SLACK_SIGNING_SECRET SLACK_PIPELINE_GITHUB_TOKEN \
  NATHAN_SLACK_USER_ID SLACK_PIPELINE_SECRET_KEY_BASE; do
  gcloud secrets add-iam-policy-binding "$secret" \
    --member="serviceAccount:$SA" \
    --role="roles/secretmanager.secretAccessor"
done
```

Note: `DB_PASS` and `ANTHROPIC_API_KEY` are already in Secret Manager from the existing backend.

### 3. Create migration job

```bash
gcloud run jobs create slack-pipeline-migrate \
  --image gcr.io/awsomapp-479523/slack-feature-pipeline \
  --region us-central1 \
  --command "bundle","exec","rails","db:migrate" \
  --add-cloudsql-instances awsomapp-479523:us-central1:awsom-student-db \
  --set-env-vars "RAILS_ENV=production,INSTANCE_UNIX_SOCKET=/cloudsql/awsomapp-479523:us-central1:awsom-student-db,DB_USER=awsom,DB_NAME=slack_feature_pipeline" \
  --update-secrets "DB_PASS=DB_PASS:latest,SECRET_KEY_BASE=SLACK_PIPELINE_SECRET_KEY_BASE:latest" \
  --memory 512Mi
```

## Deploy

```bash
bin/deploy
```

## Slack App Setup

1. Create a Slack app at https://api.slack.com/apps
2. Add slash command: `/feature` → `https://YOUR_CLOUD_RUN_URL/slack/commands`
3. Enable Interactivity: Request URL → `https://YOUR_CLOUD_RUN_URL/slack/interactions`
4. Bot Token Scopes: `commands`, `chat:write`, `chat:write.public`, `im:write`
5. Install to workspace, copy Bot Token + Signing Secret

## Run Migrations Manually

```bash
cloud-sql-proxy awsomapp-479523:us-central1:awsom-student-db --port 3306 &
DB_HOST=127.0.0.1 DB_USER=awsom DB_PASS=awsom_password DB_NAME=slack_feature_pipeline \
  bundle exec rails db:migrate
pkill cloud-sql-proxy
```

## Local Development

```bash
cp .env.example .env    # edit with your credentials
bundle install
rails db:create db:migrate db:seed
rails server -p 3002
```

## Monitoring

- **Logs**: `gcloud run services logs read slack-pipeline --region=us-central1`
- **Health**: `GET /up`
- **Jobs**: `solid_queue_*` tables in MySQL
