# what-i-did

Collects what you did on GitHub yesterday, shows it in the chat, and sends it to you as a Slack direct message. Useful before a daily standup.

## Use it

Say "what-i-did", "recap yesterday", "daily summary" or "yesterday summary".

**It sends the Slack message without asking first.** The message goes only to you. To see the summary without Slack, say "what-i-did, but do not send it to Slack".

You get:

- your pull requests, grouped by repository and type, with their state (merged, open, changes requested, closed)
- your reviews and comments
- open pull requests that wait for your review
- one or two sentences you can say at a standup

```text
📦 example-org/shop-api
✨ Features
  🔄 #125 Add tax rate column  [open]
🐛 Bug Fixes
  ✅ #123 Fix duplicate invoices  [merged]

📊 Totals for Mar 10
   1 PRs merged  |  1 PRs open  |  0 reviews/comments  |  1 repos
```

## What you need

- **macOS.** The date commands use the macOS version of `date`. On Linux, ask the agent to adapt them.
- **GitHub CLI**, signed in. Check with `gh auth status`. For private repositories, your sign-in needs access to them.
- **A Slack MCP server** connected to your agent. The skill was written for one named `MCP-SLACK`; with another server the tool names can differ.
- **Your Slack email.** The agent asks if it does not know it.

## Install

```bash
npx skills add BorisSlutski/skills/what-i-did -g -y
```

Needs Node.js 22.20 or newer. For other ways to install, update or remove it, see the [main README](../README.md#install-update-remove).

## Limits

- "Yesterday" is your calendar date, but its hours are counted in UTC. Work close to midnight can land on the wrong day.
- It covers GitHub only: no local commits that you did not push, meetings or tickets.
- GitHub's events list can lag and holds only recent activity, so check the summary before you rely on it.
- Pull request titles, including those from private repositories, go to your AI service and to Slack.
