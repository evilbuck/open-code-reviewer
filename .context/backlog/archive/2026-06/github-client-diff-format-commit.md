---
title: Split github_client.rb diff-format fix into its own commit
status: completed
priority: low
created: 2026-06-13
updated: 2026-06-13
completed: 2026-06-13
related:
  - app/services/github_client.rb
  - test/services/github_client_test.rb
---

# Split `github_client.rb` diff-format fix into its own commit

## Source

`/b-review` (2026-06-13) of the LLM credential adapter work — warning #4.
Subject: `2026-06-13.llm-credential-adapter`.

## Problem

The working tree on `fix-oauth` contains both the LLM credential adapter
work and an unrelated `app/services/github_client.rb` change that swaps
`client.patch(repo, number)` for
`client.pull_request(repo, number, accept: "application/vnd.github.v3.diff")`.
The Octokit patch method doesn't exist — it was an early-octokit leftover.
The new call uses the standard media-type negotiation to fetch the raw
unified diff.

Both are valid, both have tests, but the commit history will read cleaner
if they ship as two commits.

## Proposed change

Before committing the adapter work, either:

- `git stash` the `github_client.rb` + test changes, commit the adapter
  work, then unstash and commit `fix(services): fetch PR diff via media
  type` (or similar) separately.
- Or: leave the working tree alone, but split the commit into two.

## Acceptance

- Two commits: one for the adapter, one for the github_client fix.
- Each commit's test count matches the change scope.
