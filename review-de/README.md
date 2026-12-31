# review-de

Code review for data engineering changes: Airflow DAGs, SQL, Trino, Spark, Python, and every common Airflow operator.

It is a second opinion next to a human review. It checks the data first (grain, joins, reruns, late data), then whether each operator is the right one and is set up safely, then SQL, Spark and Python details. Every finding ends with a **Best practice** line, so the review also teaches the rule behind it.

**Trigger phrases:** "review my changes", "review-de", "review PR 123", "review this DAG", "review this SQL"

## What it checks

- **Business logic and data model:** primary key and grain, what joins drop or duplicate, deleted, recreated and late records, row choice, money and dates.
- **DAG level:** `catchup`, `max_active_runs`, `start_date`, retries and alerting, config and environment switching, Airflow 3 imports, parse-time work, idempotent reruns, incremental windows, upstream dependencies, schedule.
- **Operators:** SQL execution, `PythonOperator`/`@task`, `EmptyOperator`, sensors, data-quality operators, branch and short-circuit operators, Kubernetes/Docker, Spark, virtualenv, email, Slack, `TriggerDagRunOperator`, transfer operators, human-in-the-loop tasks, dynamic task mapping, and deprecated operators.
- **SQL and Trino:** validity, catalog and schema use, temp tables, write strategy (MERGE, DELETE+INSERT, overwrite), naming conventions, efficiency, `EXPLAIN` checks.
- **Spark and Python:** driver collects, UDFs, partitioning, secrets and logging.
- **Tests, docs and PR hygiene.**
- **Lessons from real reviews:** checks drawn from thousands of automated and human review comments on a production Airflow repository, including which findings authors accepted and which they rejected, so it avoids the usual false alarms.
- **Review style:** blocking vs non-blocking labels, confidence per finding, suggested fixes, and a cap on findings, following common guides such as [Google's code review guide](https://google.github.io/eng-practices/review/reviewer/) and [Conventional Comments](https://conventionalcomments.org/).
- **Project rules:** it reads the repo's own `REVIEW.md`, `AGENTS.md`, `CLAUDE.md` or `CONTRIBUTING.md` and applies them on top; the project's rules win.

The skill is read-only. It does not edit code, run DAGs, write tables or post PR comments unless you ask.

## Requirements

- A git checkout of the repository under review.
- `gh` CLI authenticated (`gh auth status`) to review pull requests.
- Optional: read-only database or query tools (for example a Trino MCP server) for small data checks.

## Install

**Using npx (recommended):**

```bash
# Global — available in all projects
npx skills add BorisSlutski/skills/review-de -g -y

# Project-only
npx skills add BorisSlutski/skills/review-de -y
```

**Manual copy:**

```bash
# Claude Code, personal
cp -r review-de ~/.claude/skills/review-de

# Cursor, personal
cp -r review-de ~/.cursor/skills/review-de

# Project-only (team-shared)
cp -r review-de .cursor/skills/review-de
```

Restart the agent after installing.

**Update:** run the same `npx skills add ... -g -y` command again.

**Remove:** `npx skills remove review-de -g`, or delete the folder.

## How to use

From the repository you want reviewed:

- "review my changes" reviews the current branch against the base branch.
- "review-de PR 123" reviews a pull request.
- "review this DAG" or "review this SQL" with a file path reviews one file.

## Example output

```text
Scope: PR #123 @ 1a2b3c4, dags/orders_daily.py, sql/merge_orders.sql
Verdict: REQUEST CHANGES   (P0: 0, P1: 1, P2: 2, P3: 1)
Summary: Adds a daily merge of orders into orders_dim. The insert has no
matching delete, so a rerun of the same day duplicates rows.

[P1] Rerun duplicates rows — sql/merge_orders.sql:18
Problem: INSERT runs without deleting the same interval first.
Impact: Clearing the task for a day doubles that day's rows in orders_dim.
Fix: DELETE the interval by the full natural key before the INSERT, or use MERGE.
Best practice: A task run twice for the same interval must give the same result.
```

For full usage instructions see the [repo README](../README.md).
