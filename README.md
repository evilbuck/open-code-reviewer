# opencode-reviewer

Automated code review for GitHub pull requests using AI-powered harness workflows.

## Setup

### Prerequisites

- Ruby 4.0.0 (managed via mise)
- SQLite3

### Installation

```bash
bundle install
bin/rails db:setup
```

## Configuration

### GitHub OAuth (required for multi-user mode)

Register a GitHub OAuth app at https://github.com/settings/applications/new and set:

| Env Var | Description |
|---|---|
| `GITHUB_CLIENT_ID` | OAuth client ID from GitHub |
| `GITHUB_CLIENT_SECRET` | OAuth client secret from GitHub |
| `GITHUB_API_BASE` | Optional: custom GitHub API endpoint (default: https://api.github.com) |

Add to `.env.local`:

```
GITHUB_CLIENT_ID=your_client_id
GITHUB_CLIENT_SECRET=your_client_secret
```

### Legacy single-user mode (optional)

If you don't want OAuth, set a personal access token:

| Env Var | Description |
|---|---|
| `GITHUB_TOKEN` | Personal access token with `repo` scope |

### Production basic auth (optional)

In production, basic auth gates the app unless a user is signed in via OAuth:

| Env Var | Description |
|---|---|
| `REVIEWER_USER` | Basic auth username |
| `REVIEWER_PASSWORD` | Basic auth password |

## Running

```bash
bin/dev          # Start Rails + SolidQueue
bin/rails server # Rails only
```

## Testing

```bash
bin/rails test
```

## Architecture

- **Rails 8.1.3** with SQLite3
- **OmniAuth + omniauth-github** for GitHub OAuth
- **SolidQueue** for background job processing
- **ruby_llm** for AI model integration
- **Harness engine** for workflow-based review pipelines

## User Flow

1. Sign in with GitHub (OAuth)
2. Connect repositories to watch
3. View open PRs and trigger reviews
4. Reviews run asynchronously via SolidQueue
5. View review results on the Reviews page
