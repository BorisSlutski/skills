# Skills

Four [Agent Skills](https://agentskills.io) for Claude Code, Cursor, Codex and other coding agents. A skill is a folder of instructions that your agent reads when your request matches it. You install it once, then ask in plain language.

## Which one do I need?

| I want to | Skill | Say this to your agent | Needs |
|---|---|---|---|
| Turn data or notes into a good-looking page I can open offline | [local-page](local-page) | "Make a local page from budget.csv" | Nothing extra |
| Get a second opinion on Airflow, SQL, Trino or Spark changes | [review-de](review-de) | "review my changes" | A git checkout; `gh` for pull requests |
| Move my setup to a new Mac | [mac-migration-audit](mac-migration-audit) | "Audit this Mac before I switch" | macOS |
| Get a summary of what I did on GitHub yesterday | [what-i-did](what-i-did) | "what-i-did" | macOS, `gh`, a Slack MCP server |

## Quick start

You need [Node.js](https://nodejs.org) 22.20 or newer (`node -v` shows yours).

1. Install one skill, for example `local-page`:

   ```bash
   npx skills add BorisSlutski/skills/local-page -g -y
   ```

2. Start a new agent session, so that the agent sees the skill.
3. Ask for what you want: "Make a local page that compares these three bicycles." In Claude Code you can also type `/local-page`.

Each skill's README lists what it needs, what it changes and its limits. Read it before the first use.

## Install, update, remove

| Task | Command |
|---|---|
| See what is here without installing | `npx skills add BorisSlutski/skills --list` |
| Install one skill for all your projects | `npx skills add BorisSlutski/skills/review-de -g -y` |
| Install one skill in the current project only | `npx skills add BorisSlutski/skills/review-de -y` |
| Install all four | `npx skills add BorisSlutski/skills --skill '*' -g -y` |
| See what you have installed | `npx skills list -g` |
| Update | `npx skills update -g -y` |
| Remove one | `npx skills remove review-de -g -y` |

With `-g`, the files go to `~/.agents/skills/<name>`, and Claude Code gets a link in `~/.claude/skills/<name>`. The installer finds the agents you use. Avoid `--all`: it adds the skills to every agent the installer knows, including ones you do not have.

**Without Node:** clone this repo and copy the skill's folder.

```bash
git clone https://github.com/BorisSlutski/skills.git
mkdir -p ~/.claude/skills
cp -R skills/local-page ~/.claude/skills/
```

For Cursor, use `~/.cursor/skills` instead.

## Before you use a skill

- **Read it first.** A skill runs with the same permissions as your agent. `SKILL.md` is plain text, so you can check what it asks the agent to do.
- **Your agent reads your data.** Files, diffs and activity that a skill works on are sent to the AI service you use. Its privacy terms apply.
- **Know what leaves your computer.** `what-i-did` sends you a Slack message without asking first. `review-de` posts comments only after you agree. The other two send nothing themselves.

## If something does not work

| Problem | What to do |
|---|---|
| `does not provide an export named 'crc32'` or `Unsupported engine` | Your Node.js is too old. Install version 22.20 or newer, or copy the folder by hand. |
| The agent does not use the skill | Start a new session. Then name it: "use the local-page skill". Check it with `npx skills list -g`. |
| `mac-migration: command not found` | Add it to your `PATH`; see the [skill's README](mac-migration-audit/README.md#install). |

## All skills

This table is generated from each `SKILL.md`. The descriptions are what the agent reads to decide when to use a skill.

<!-- SKILLS_TABLE_START -->
| Skill | Description |
|-------|-------------|
| [local-page](local-page) | Makes one self-contained HTML page from a request and optional data, saves it on the user's computer and opens it in the browser. No hosting, account, server, build step, tracking or network requests. Use when the user asks for a local or offline page, a single HTML file, or a page to look at or print for personal things such as a household budget, trip plan, workout log, reading list, or a comparison before buying something. Also use for "turn this list, CSV or notes into a page". Do not use for multi-page websites, apps that need a server or shared storage, or pages that must be published online. |
| [mac-migration-audit](mac-migration-audit) | Audits an existing macOS environment in read-only mode and generates migration reports, installation scripts, and step-by-step setup guidance for recreating the working environment on a new Mac. Use when the user mentions Mac migration, new Mac setup, environment recreation, Mac audit, create-image, unimage, dev environment backup, or asks to inventory applications, tools, dotfiles, repos, or cloud sync before switching machines. |
| [review-de](review-de) | Review data engineering changes (Airflow DAGs, SQL, Trino, Spark, Python) for data correctness, reruns, operator setup and performance. Use for a PR or local diff, "review my changes", "review-de", or a DAG/SQL review. |
| [what-i-did](what-i-did) | Summarize yesterday's GitHub activity and send a Slack DM with the recap. Use when user says "what-i-did", "recap yesterday", "daily summary", or "yesterday summary". |
<!-- SKILLS_TABLE_END -->

## Add a skill

1. Create `your-skill-name/SKILL.md` at the repo root. The folder name and `name` must match. Keep `description` on one line:

   ```yaml
   ---
   name: your-skill-name
   description: What it does and when to use it. Include trigger phrases.
   ---
   ```

2. Add a `README.md` for people: what it does, an example request, what it needs, what it changes, and its limits.
3. Update the generated table, then validate:

   ```bash
   npm run generate
   npm run validate
   ```

4. Add a row to "Which one do I need?" by hand.

Keep `SKILL.md` under 500 lines, and move long reference material to a separate file. This repo is public: do not use names, table names or ticket titles from your work in examples.

## Licence

[MIT](LICENSE)
