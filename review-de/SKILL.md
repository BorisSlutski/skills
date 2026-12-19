---
name: review-de
description: Review data engineering changes (Airflow DAGs, SQL, Trino, Spark, Python) for data correctness, reruns, operator setup and performance. Use for a PR or local diff, "review my changes", "review-de", or a DAG/SQL review.
---

# Data engineering review

Review a data engineering change the way a senior data engineer would. First check that the data is right (population, grain, reruns, late data), then that each Airflow operator is the right one and is set up safely, then the SQL, Spark and Python details.

The review is read-only. Do not edit files, run DAGs, write tables, post PR comments, approve or merge unless the user asks for that action.

## 1. Scope

- **PR:** `gh pr view <n> --json title,body,baseRefName,headRefOid` and `gh pr diff <n>`. Read existing review threads and bot comments so you do not repeat answered points.
- **Local change:** `git diff <base>...HEAD` (base is usually `origin/main` or `origin/master`), plus staged, unstaged and new files meant for the PR.
- Read every changed file in full, not only the hunks. Also read the project README, its config module, the SQL files the DAG renders, and one or two sibling DAGs that solve a similar problem.
- **Project conventions win.** Look for `REVIEW.md`, `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md` or `.cursor/rules/` at the repo root and in the changed folders. Precedence when rules conflict: the user's instructions, then project review files, then project conventions, then this skill, then style preferences. Note the conflict in the report.
- State the base, head and files you reviewed. Review only what the change adds or makes worse; mark older problems as pre-existing.
- **Review depth.** Quick review for up to 5 files of low-risk change (docs, config, owners, schedule text): surface scan, no deep tracing. Full review for anything else, and always for SQL, writes, deletes, credentials or schedule logic. The user can choose either.
- **Large changes.** For more than about 15 files, group the files by pipeline or table and review each group; when the runtime supports parallel agents, give each group to one agent and merge the results, removing duplicates.

## 2. Workflow

1. Understand the intent from the PR title, description and README: what table or output changes, for whom, and why. Look at the design in context: does this belong here, and is it the simplest shape that works?
2. Business logic and data model (section 3). Spend most of the effort here for any SQL, Spark or table change.
3. DAG level (section 4).
4. Operators (section 5): for each operator class in the diff, check "right tool?" and its "check" list.
5. SQL and Trino (section 6), Spark and Python (section 7).
6. Tests, docs and PR hygiene (section 8).
7. Verify before you assert (section 9), then filter with the calibration rules (section 10).
8. Write the report (section 11).

## 3. Business logic and data model

Answer these for every output table the change writes:

- **Grain and key.** What is the primary key? Does every join keep it unique? Can several rows per key arrive from different sources or statuses (for example a pending and an approved row for one transaction)?
- **Population.** What does each filter keep or drop? What does an inner join silently drop, and what does a left join silently keep? Does `count(*)` count what the business means? Is test or internal traffic excluded on purpose?
- **Source field.** Is the field populated for all dates? Is it deprecated or replaced by a newer source?
- **Lifecycle edge cases.** Deleted records, deleted then recreated (same day and later), rollbacks, status changes, updates arriving late or out of order, entities with no activity in the period.
- **Row choice.** `max_by`, `min_by`, `first` or `row_number()` pick the row the business means (first vs last, created vs updated), with a deterministic tie-breaker. Related attributes taken by separate `min_by`/`max_by` calls come from the same source row when they belong together.
- **Event vs state.** When an event is inferred from SCD or audit rows, the field marks the event itself, not a forward-filled state that over-counts.
- **Date bucket.** Daily, weekly and monthly metrics use the timestamp of the business event, not row-start or ingestion time. Time zones are explicit.
- **Money.** Currency is normalized before amounts are compared, summed, coalesced or named `*_usd`.
- **Entity placement.** Every column belongs to the entity of the table's grain. Logic repeated in several pipelines becomes its own table. A helper flag that every consumer must remember to filter on is a trap.
- **Experiments and cohorts.** Control, treatment, placeholder, dummy and production traffic are told apart by source semantics, not by label alone. Ask for the measured row-count impact when an inclusion or exclusion change can move metric dates or denominators.
- **Tribal knowledge.** When a heuristic needs domain knowledge to validate, ask for the source-of-truth table, the event definition or a short PR note.
- **Dynamic JSON.** When a JSON schema is inferred at runtime, optional fields cannot disappear and break downstream selects.
- **Legacy ports.** When migrating an old job, aim for the right design instead of a 1:1 copy, but only where you can name the concrete problem.
- **Unknown vs empty.** "No record" and "ended" or "zero" are different states. A failed lookup, an empty classification source or a missing config is not the same as "nothing to do": the code fails closed instead of treating it as empty.
- **Ties.** Events with the same timestamp are resolved with a deterministic tie-breaker before collapsing periods or picking the latest row.
- **Downstream impact (blast radius).** For a changed column, grain, filter or volume, name the consumers (downstream tables, dashboards, exports, alerts) and what happens to them. Ask whether lineage was checked when the amount of saved data changes.
- **Evidence.** When the answer depends on the data, ask for or run a small read-only query: row counts, distinct keys, nulls in key columns, % difference in changed columns. Ask whether the change was run end to end for at least one real day.

When the business intent is unclear, ask a question instead of stating a defect.

## 4. DAG level

**Definition:**

- `catchup` is set on purpose (usually `False` unless backfill by catchup is the design). `max_active_runs` limits overlapping runs when tasks write the same tables (usually `1`).
- `start_date` is a fixed date, not `datetime.now()`. `schedule` is explicit.
- Failure handling: `retries` and `retry_delay` in `default_args`, failure and success callbacks or alerting that someone will see. No alert storms (a task-level alert plus a DAG-level alert for the same failure).
- `owner`, `tags`, `description` and `doc_md` (ideally from the README) are set.
- Team constants (connection ids, schemas, channels, emails) come from one config module, not repeated string literals.
- Environment switching (prod vs dev or sandbox catalog, schema, recipients) happens in one place.
- Folder layout keeps the DAG file thin: definitions in `dags/`, logic in a library module, SQL in `.sql` files found through `template_searchpath`.
- Task ids are snake_case and verb-noun. A live DAG's `TaskGroup` `group_id` is not renamed: it is part of every task id and breaks clears, reruns and branch targets.
- `render_template_as_native_obj=True` only when a field needs a non-string from Jinja (a JSON Variable, an XCom dict, `conf="{{ dag_run.conf }}"`, a boolean Param). It is a whole-DAG switch that retypes every pure-expression field.
- Params are typed (`type='boolean'`, `'integer'`, `enum`, `format='date'`) so bad input fails at trigger time.
- `dagrun_timeout` is longer than the slowest task's `execution_timeout` plus its retries and `retry_delay`, or the retry the design relies on never runs.
- Custom macros (`user_defined_macros`) are serializable on Airflow 3.
- Imported names exist in the installed versions (exceptions, hooks, provider classes); a wrong import fails the whole DAG at parse time.

**Airflow version:**

- On Airflow 3, flag `airflow.models.Variable`, `airflow.hooks.base`, `airflow.operators.*` and other moved import paths. Use `airflow.sdk` (`Variable`, `Param`, `TaskGroup`, `Label`, `task`, `dag`) and `airflow.providers.standard.*` operators. Follow the import style the repo already uses when both work.
- Every macro and placeholder in SQL is provided by the execution path. Common ones: `{{ ds }}`, `{{ data_interval_start }}`, `{{ data_interval_end }}`, `{{ prev_data_interval_end_success }}`, `{{ params.* }}`, `{{ var.value.* }}`, `{{ conn.* }}`.
- New params, XCom keys or bounds still render when an old DagRun is cleared, and do not then scan unbounded history or skip delayed data. A README that documents another recovery path (for example clearing the whole task group) is enough.
- SQL that relies on runtime substitution by a wrapper (`{catalog}` with `.format()`) instead of native Jinja is called out, and the wrapper still injects the value after a refactor.
- **Deprecations (warning only):** when code changed by the PR uses a deprecated API, name the replacement and any removal deadline. If the warning comes from inside a third-party package, recommend upgrading or tracking that dependency instead of a source change.

**Runtime behavior:**

- No heavy work at parse time: no database, HTTP or large file I/O at module level, no `Variable.get()` in top-level code. The scheduler re-parses DAG files continuously.
- Loop-generated tasks use a count known at parse time; use dynamic task mapping for runtime-sized lists.
- **Idempotency:** running the same interval twice gives the same result. An insert without a matching delete, or an append on a non-unique key, duplicates rows.
- **Run-scoped staging:** staging and delta tables are keyed by the DAG run (run id or interval) when two runs, a retry or a manual run can overlap, so one run cannot read or drop another's rows.
- **Manual and cleared runs:** manually triggered runs and runs with a conf still have the dates they need (data interval, Params); cutoffs are anchored to the run's logical date or interval, not `now()`, so a rerun of an old day reprocesses that day. Checks that judge the current moment on purpose are the exception and say so.
- **Write order:** build into staging, validate, then replace or merge into the final table. Keep source or pending rows until the MERGE succeeds. Persist progress state before mutating shared history. Validate every chunk before appending any of them.
- **Side effects on retry:** a retried task does not resend a Slack message, email or external API write that already succeeded, unless that is intended.
- History and incremental paths both work. Read both branches of any Jinja mode toggle (`{% if %}`, `'/*' if ...`) and check each renders the intended SQL.
- The incremental window uses a technical change timestamp (`updated_at`, a row-update column, event time), not a business date like `created_date`. Long-running entities are re-fetched when they change state.
- Incremental deletes use the full natural key (IDs can repeat across sources, clusters or partitions), and the delete range matches the fetch field so no stale rows stay when the window moves. When fetch and delete strategies depend on each other, they are coupled in code, not only in comments: an unsupported combination fails fast.
- **First run and bootstrap:** the default run mode, lower bound and target-table existence checks cannot force an incremental run before history exists, or skip older valid records forever.
- **Historical rebuilds:** date, quarter and window logic is correct for old and future data, not only the current partition.
- **Full-refresh tables:** freshness gates and minimum-volume checks cover every source that can change the output, so a stale or empty source cannot rewrite correct history.
- Append-only windows have late-arrival protection (lookback, merge or reprocessing). For a lookback or buffer change, ask what it repairs and what new risk it adds.
- Every upstream table the SQL reads, including small lookup tables, is covered by a sensor, dataset or asset dependency, or an explicit reason. Do not wait on a table this DAG builds itself. Continuously updated system logs often have no freshness signal on purpose.
- Publish and alert tasks do not run after a failed upstream: flag failure-tolerant trigger rules (`all_done`, `none_failed_min_one_success` on a path that can fail) in front of a publish, swap or notification.
- The schedule is not earlier than upstream readiness and not later than needed. A sensor that waits for every part of a source when the job reads only some parts delays the DAG for nothing; wait on the parts it reads.
- A new downstream DAG waiting for a table that was never delivered fails on its first run; a documented one-time manual clear is fine.
- **Runtime moves:** code moved between worker, triggerer, Kubernetes or Spark has the IAM, connection extras, package versions and network access it needs there.
- **Operator swaps:** compare Airflow semantics, not code shape. A reschedule sensor, a branch, a mapped trigger and a success chain differ in polling, skip, retry and fail-fast behavior; keep the intended one.
- **Cleanup:** no leftover local files, temp CSVs, staged tables or one-time migration code after a successful run. Deletes are safe to repeat, and large delete sets are batched when query-size limits are realistic.
- One-time or manual DAGs (`schedule=None`, "migration" or "one time" in the docs) skip recurring-run rules, but still may not delete or overwrite production data without a bound, or stay scheduled after the one-time run.

## 5. Operators

For each operator in the diff: is it the right tool, and is it set up correctly?

### SQL execution: `SQLExecuteQueryOperator`, `TrinoOperator`, warehouse operators
- Use for SQL the pipeline owns: transforms, CTAS, MERGE, INSERT, maintenance.
- Choose instead: a transfer operator for moving data between systems, a data-quality operator for checks, a Spark operator for heavy processing that Trino cannot do well.
- Check: the right `conn_id` for the data's access level (restricted, secured or encrypted schemas often need a separate credentialed connection; generic SQL operators cannot always carry it). Read the operator's code for every setting the secure path needs: some need both an enable flag and a connection id, and silently fall back to a default connection when one is missing. Check both the DAG and the rendered SQL, data-quality and Spark files for restricted tables. Substantial SQL lives in `.sql` files. Parameters go through `params` or `parameters`, not string formatting. Multi-statement files are split or run with the operator's split option. `retries` and `execution_timeout` are set for long queries.

### `PythonOperator` and `@task`
- Use for ordinary Python that has no dedicated operator.
- Choose instead: `PythonVirtualenvOperator` or `ExternalPythonOperator` for extra packages, `KubernetesPodOperator` or a container operator for heavy dependencies or compute, a provider operator when one represents the outcome.
- Check: no heavy compute or large DataFrames in the worker. XCom carries only small values (ids, counts, paths), not data; a result check does not depend on XCom pushing being on. Database access uses an Airflow connection via a hook, never hardcoded credentials, and never an unauthenticated or laptop-only client against restricted data. Long calls set `execution_timeout`. External API calls check the response (`raise_for_status()`), verify TLS certificates, and use a bounded retry budget that retries only known transient errors. Nothing logs secrets, tokens, connection extras, response bodies with session data, or PII. `print` is replaced by the task logger.

### `EmptyOperator`
- Use only as a join node for branch merges or many-to-many fan-in, with `trigger_rule` set (`ONE_SUCCESS` or `NONE_FAILED`).
- Flag decorative start/end tasks and dummy branches added only for local runs.

### Sensors: `SqlSensor`, `PythonSensor`, `ExternalTaskSensor`, `FileSensor`, `S3KeySensor`, custom sensors
- Prefer data-aware scheduling (datasets/assets) or a platform freshness sensor when one exists.
- Check: `mode='reschedule'` or `deferrable=True` for long waits so a worker slot is not held; a `timeout` that fits the schedule; a sensible `poke_interval`; `soft_fail` only on purpose. `ExternalTaskSensor` aligns `execution_delta` or `execution_date_fn` with the upstream schedule. A sensor on restricted data uses a connection that can read it; a sensor that reads only platform metadata needs no data credentials, so do not ask for them. Freshness sensors that only track production tables may name the production table even when the SQL reads a sandbox catalog. Table freshness checks use a real change timestamp, not partition existence alone.

### Data quality: Great Expectations operators, `SQLColumnCheckOperator`, `SQLTableCheckOperator`, `SQLCheckOperator`
- Use for deterministic checks: unique key, not null, accepted values, row count, freshness.
- Check: a check runs after every write to a published table; better, the delta or staging table is validated before the merge or swap. The connection can read restricted tables. Failing checks fail the task unless the PR documents an alert-only phase. Each expectation has a description. Challenge both missing and unjustified upper bounds. Schema-compatibility and anomaly detection are separate concerns from row-level checks.

### `BranchPythonOperator` and `@task.branch`
- Use for branching on a Param, flag or query result.
- Check: returned ids are direct downstream tasks; ids inside a TaskGroup are `group_id.task_id`; the merge task sets `trigger_rule`; the branch decides only and does no real work; edges have `Label`s. A boolean Param is a real `bool` (`type='boolean'`); the string `'False'` is truthy.

### `BranchDateTimeOperator`, `BranchDayOfWeekOperator`
- Use only when the condition is fully expressed by their parameters. A second condition or an XCom means `BranchPythonOperator`.
- Check: bounds are inclusive wall-clock times; `use_task_logical_date` is intended. `WeekDay` is ISO (Monday=1), unlike Python `weekday()` (Monday=0).

### `ShortCircuitOperator` and `@task.short_circuit`
- Use for a gate with no alternative path. It skips everything downstream by default; check `ignore_downstream_trigger_rules` and the trigger rules of tasks that should still run.

### `BranchSQLOperator`
- Use only when its single `conn_id` can read the data. For restricted data, use `BranchPythonOperator` with a hook on the right connection.

### Container and Kubernetes: `KubernetesPodOperator`, `DockerOperator`, platform container operators
- Use for Python or tools that need their own image, heavy dependencies, external APIs or isolated compute.
- Check: the image tag is pinned (not `latest`) when reproducibility matters; credentials arrive through Airflow connections or secrets mounted as environment variables, never in `arguments`; resources (CPU, memory) are set on purpose; pod logs and cleanup (`on_finish_action`) are configured; `execution_timeout` is set.

### Spark: `SparkSubmitOperator`, Databricks, EMR, Dataproc, Kubernetes Spark operators
- Use for a real Spark application chosen on purpose. Ask "would this be simpler in Trino or SQL?" before accepting Spark, and the reverse for a huge Trino job.
- Check: jobs on restricted or encrypted storage run on a cluster and identity with that access; connections are forwarded, not embedded; `execution_timeout` is set; custom `spark_conf`, executor counts or memory have a reason; the operator waits for completion or a matching sensor follows it.

### `PythonVirtualenvOperator`, `ExternalPythonOperator`
- Use for tasks that need packages not in the Airflow image (LLM clients, special SDKs).
- Check: `requirements` are pinned; `system_site_packages=False` unless needed; the package index is set when the team uses a private one; project code is importable in the venv; `execution_timeout` is set. Jinja in `op_kwargs` may not render as expected; check what the callable receives.

### `EmailOperator`
- Check: recipients come from config and switch by environment, never hardcoded personal addresses. HTML comes from a template. Not used for task-failure alerts when the team has an alerting system.

### Slack: `SlackAPIPostOperator`, `SlackWebhookOperator`, Slack helpers
- Check: the channel comes from config and routes to a test channel outside production; empty reports are skipped unless wanted; Slack is for data reports, not as the only failure alert.

### `TriggerDagRunOperator`
- Check: `trigger_rule='none_failed'` at the end of a pipeline with branches; `wait_for_completion` chosen on purpose (fire-and-forget vs blocking); `conf` values are strings unless the DAG renders native objects; `reset_dag_run` and `logical_date` are intended. Ask whether a dataset/asset or sensor in the downstream DAG would be a looser coupling.

### Transfer operators (`*ToS3Operator`, `S3To*Operator`, `GCSToBigQueryOperator`, and similar)
- Prefer a maintained transfer operator over hand-written Python or SQL when one matches the source and target.
- Check: write mode (append vs overwrite) matches the idempotency plan; schema handling is explicit; the target is staged and swapped when a bad run could overwrite good data.

### LLM and AI tasks (prompt calls, agents, batch inference)
- Check: the prompt or model version used in a scheduled DAG is released and tested, not a draft; a new version goes behind a flag or non-production rollout first. Model output is validated (schema, allowed values) per row, and invalid answers are handled per case instead of failing or silently passing the whole batch. Data read from tables or the web is untrusted input to an agent: it cannot widen what the agent can read or write (prompt injection). Cost and rate limits are bounded. Prompts and responses with PII are not logged.

### Human-in-the-loop and approval tasks
- Check: the timeout and what happens when nobody answers; the decision window of the ask and the wait match.

### Dynamic task mapping (`expand`, `partial`) and loop-generated tasks
- Mapping fits runtime-sized lists. Check `max_active_tis_per_dag`, `max_active_tis_per_dagrun` or pools so a large list does not overload the database, and that mapped inputs are small.
- Loop-generated tasks need a parse-time count and must not chain one after another.

### Deprecated or legacy operators
- Flag operators the repo or Airflow marks as deprecated (for example `airflow.operators.*` paths on Airflow 3, `DummyOperator`, provider operators replaced by `SQLExecuteQueryOperator`), and `BashOperator` running scripts that belong in Python or a container.

## 6. SQL and Trino

- **Validity (blocking):** render each changed template with the DAG's params and validate it (`EXPLAIN (TYPE VALIDATE)` in Trino, or a parser) when tools are available. If you cannot validate, say so; do not call it valid. Changed `.json` files parse strictly.
- **Catalog and schema:** tables this DAG builds use the environment parameter; tables it only reads from other teams use their stable production names. No leftover dev or sandbox names from local testing.
- **Schemas by purpose:** staging, delta and intermediate tables go to a temp or staging schema, published tables to the domain schema. A table that several jobs reuse is published, not temp. Temp tables are replaced each run or cleaned up.
- **Table lifecycle:** `CREATE OR REPLACE TABLE` instead of `DROP` then `CREATE`. Prefer table-format snapshots and time travel (Iceberg, Delta) over physical backup copies.
- **Write strategy:** ask why MERGE, DELETE+INSERT, INSERT OVERWRITE or INSERT. A MERGE fails or misbehaves when one delta holds several rows per key; dedup the delta first. Table-wide `UPDATE` or `MERGE` in a scheduled job needs a bound and expected row counts.
- **Schema changes:** when columns are added, removed or renamed, the target schema already matches before the job runs, and MERGE, append and delete logic no longer references old names. `CREATE TABLE IF NOT EXISTS` never adds a column to a table that already exists, so the `ALTER` runs before deploy in every environment; ask for the deploy order. New fields sent to an external system that ignores unknown fields need the destination updated first, or a read-after-write check. Ask who consumes a renamed column.
- **Row-update timestamp and watermarks:** rows rewritten by a MERGE or SCD update get a fresh update timestamp. The incremental watermark covers every column that can change the output, including derived ones, or downstream incremental readers miss the change.
- **Dedup before publish:** staged rows are deduplicated on the target key before MERGE or INSERT; duplicates in a log feed are collapsed before loading.
- **Log and append tables:** ask why MERGE instead of DELETE+INSERT or plain append, and what it does to table files (many small files, rewrite cost on table formats like Iceberg).
- **Conventions (naming is warning only):** published tables carry a row-update timestamp (not needed on scratch tables the same run drops, internal staging intermediates, or export tables whose columns are a partner contract). Consistent table suffixes (`_daily`/`_hourly`/`_log` facts, `_acc` accumulating facts, `_dim`, `_scd`/`_active_scd`, `_funnel`, wide tables per entity, `_delta`, `_staging`). Column names are specific (`response_json`, not `response`). Columns are snake_case with `is_`/`has_` booleans, `_count`, `_ts`, `_date`, and `_usd` for converted money. SCD tables have `start_date`, `end_date`, `is_current`, with one far-future sentinel shared by sibling tables.
- **Picking one row:** when a query does not aggregate, use `DISTINCT` (or a window with an explicit order) to pick one row, not `MAX`. Keep `MAX` for real aggregates.
- **No guessed fallbacks:** flag `COALESCE` to an invented value, `TRY`, or a second query path that hides bad data, unless the change explains the handling.
- **Readability:** `IS DISTINCT FROM` instead of null-safe `OR` chains; compute a window value (lag, rank) once in a CTE instead of repeating it; meaningful aliases, not `t1`, `t2`.
- **Efficiency (Trino is memory-bound):** filter before joining and filter the big fact table first; filter on partition columns; semi-joins as `JOIN` or `EXISTS`, anti-joins as `LEFT JOIN ... IS NULL` or `NOT EXISTS`; `UNION ALL` unless dedup is wanted; no top-level `ORDER BY` in CTAS; no `GROUP BY` without aggregates; no extra CTE layers or double casts; do not scan the same big table several times in parallel tasks (materialize once). Base performance findings on table size or run time; do not flag a full scan of a small table.
- **`GROUP BY AUTO`:** optional suggestion only when every non-aggregate select expression is a grouping key; never blocking.
- **Large event history and retention:** recurring reads of event or log tables with a retention or archive limit have a runtime-derived lower bound on the event date (`data_interval_start`, `prev_data_interval_end_success`, `ds`), not a fixed date that ages past the limit and not an upper bound only. Check the branch that runs in history, backfill or full-rebuild mode, including `{% if %}` blocks that drop the bound. One-time seeds (`CREATE TABLE IF NOT EXISTS ... AS SELECT` that never rescans) are exempt. Per-row lower bounds from a join (an install or signup date) are not a global bound; ask for evidence. Inspect SQL built in Python and Spark filter chains directly. Scan size or a missing upper bound alone is not proof of old reads; the question is how far back the permitted dates reach.
- **Plan check when it matters:** `EXPLAIN` shows partition pruning, no `Filter` above `TableScan` for pushable predicates, broadcast joins only for small tables, and no extreme skew.

## 7. Spark and Python

- Spark: no `collect()` or `toPandas()` on large data; built-in functions before Python UDFs (pandas UDFs if a UDF is needed); challenge `repartition` by ids, `persist` without `unpersist`, and custom memory or executor numbers; watch skewed join keys; filter event tables by date in the DataFrame chain.
- Python: readable over clever; typed config (`dataclass` or Pydantic) when a pattern will grow to more entities; one source of truth for generated lists; unsafe config combinations fail at construction time.
- Secrets live in Airflow connections, Variables or a secrets backend, never in code or CLI arguments. Logs show at most a username or connection id.
- Values from `params`, `dag_run.conf`, `run_id`, Variables, repo config and team-owned config stores are trusted internal input; do not call them SQL injection (at most one low-priority validation note per PR). A `Param` with `enum` or a date `format` is validated at trigger time. Manual DAGs under a shared team connection need no per-user ownership checks; flag access only when the triggerer can reach data they could not before. Do flag free-form values that choose a table or schema the task writes to, deletes from or drops, and values from external or user-generated data.
- Access-control or policy-update jobs fail closed when the classification source is empty, stale or partial, and fail the task when the external update is rejected. No committed placeholder IDs, usernames, endpoints or TODO defaults in scheduled DAGs.
- Symlinks inside the DAG folder (for example agent config folders) are excluded in `.airflowignore`, or the DAG walk loops and fails.
- A pattern that starts with one entity but will grow keeps table names, SQL and options in entity config, not hardcoded in task logic.
- Temporary compatibility code has a comment saying why and when it goes away.
- Refactors keep old behavior; check no helper was dropped on the way.
- New helpers another DAG could use belong in the shared utils module, written generically. Reuse existing helpers instead of adding near-copies.
- Functions with no production caller (only tests use them) are dead code; the rule that really runs is somewhere else.
- Exceptions are not swallowed: a broad `except` that only logs hides failures and leaves a green run with missing data. Only the step that can fail sits inside `try`.
- Public functions have type hints; time values are compared with the same type and time zone (a `date` vs `timestamp` vs string mix raises or compares wrong).
- New `TODO` or `FIXME` lines in the change have an owner or a follow-up.

## 8. Tests, docs and PR

- Tests cover the failure mode that motivated the change, not only the happy path: window boundaries, key collisions that over-delete, invalid config failing fast. Grain fixes reconcile at the business grain, not only row counts. A DAG import test catches parse errors. SQL-only DAGs do not need empty test files.
- For each new test, ask which reverted line would make it fail. Tests that assert on SQL text (substrings, exact formatting) break on harmless edits and do not test behavior; prefer running the logic on small fixtures.
- The project README describes behavior, sources, assumptions and how to run history and incremental loads. Flag a README that becomes wrong after the change (warning only).
- Remove commented-out code and noise comments. Ask for a short comment on non-obvious logic: a `max_by` choice, a dedup rule, a magic number, an exclusion list.
- One topic per PR: unrelated changes (a shared alert format, another DAG's test) move to their own PR. No stray files, generated caches or local test DAGs; ignore files (`.airflowignore`, `.gitignore`) are not narrowed by accident.
- The PR description lists new Variables, connections, secrets, manual table creation and the deploy order, so they exist before merge.
- High-risk changes (deletes, rewrites of history, schema changes on published tables) say how to roll back: table snapshot, revert plus backfill, or a feature flag.

## 9. Evidence bar

- Read the full function or query before claiming a defect. Name the input or condition that triggers it.
- Confirm the problem is in the change or newly exposed by it. If it is pre-existing, say so and block only when the change makes it worse.
- Search for an existing helper or sibling pattern before claiming duplication.
- Check framework and operator behavior in the installed source or docs before claiming it: default arguments (for example whether an operator already splits multi-statement SQL, or the `catchup` default), which fields are templated (`template_fields`), how skips propagate through branches, and that in reschedule mode a sensor's `execution_timeout` counts only running time, not the waits. Many rejected review comments come from guessing these.
- Check that a suggested target exists (a schema, a helper, a channel) before telling the author to move something there.
- When a finding depends on production data and read-only query tools are available, run a light check: filter to the latest one or two partitions, use `LIMIT` or aggregates, at most 5 queries per table, never scan full event history. If a call fails for permissions or time, say the check did not run.
- Do not suggest fixes that change behavior beyond the PR's goal unless that change is the safety requirement, and say so when it is.
- Be precise with repository facts and domain labels: if the code shows a value is a control, dummy or source-specific record, call it that.
- Prefer no finding over a speculative one. Merge findings with the same root cause. Do not invent findings to fill a section.

**Table QA** (only when the change creates or writes a table, changes its columns, or the PR names a table to check, for example `qa-table: <catalog>.<schema>.<table>`; skip for Python-only refactors, schedule or owner edits, tests and docs):

1. Resolve the table: an existing table in its production catalog, or the table the PR names. Do not guess a catalog. A missing table is not a finding on its own.
2. Schema against the code: a column the SQL writes that the table lacks, a type mismatch, or a MERGE key not in the table is P0. Check the row-update timestamp column exists.
3. Column types match names: an id or `_date` stored as text, or a boolean stored as an integer, is worth a sample query.
4. Business sanity (at most 3 queries): duplicates on the grain key, nulls in key columns, a big row-count change between the latest two partitions. Report only clear failures.
5. Before flagging a breaking rename or drop, read the table's owner, description and consumers in the catalog or lineage tool.
6. Metadata tools first; queries filter to the latest 1–2 partitions with `LIMIT` or aggregates; at most 5 queries per table and 3 tables per review; never query raw event history.

## 10. Calibration: what not to flag

These rules never suppress data loss, broken SQL or DAGs, or secrets and PII in logs.

- Trade-offs documented in the PR, README, design logs, ADRs, runbooks, docstrings or SQL comments, including "phase 1", "v1" and "follow-up" decisions. Flag only code that does not match its document.
- Late-arrival or stale-window risks that a documented source contract rules out (for example immutable IDs).
- An accepted, documented risk more than once per PR, or again on sibling DAGs that reuse the same contract.
- New-source seeding or backfill the PR description explains.
- Paths in project docs that are relative to the project folder; check both before calling one broken.
- A behavior change that is the stated goal of the PR. For reverts, compare with the state before the reverted change.
- Points already answered in earlier review threads, or lines a later commit removed.
- Data-shape concerns already answered by a validation query in the PR.
- Patterns copied from sibling DAGs in the same folder: mention as pre-existing, do not block.
- Tables or columns created by hand before the PR; check the schema before calling one missing.
- Timeout or deadline concerns without an observed or expected run time.
- Formatting, quote style and other linter-level nits.
- A grain or uniqueness concern the author disproved with data (for example "every site has exactly one app in all history").
- Recurring-run risks that the schedule rules out (for example a backfill reach that a daily DAG never takes), unless the change adds a path that does.
- Throwaway or test PRs marked as never to be merged.
- Known limitations the PR states with a follow-up.

## 11. Report

Start with the scope and a verdict, then findings ordered by priority and file.

```text
Scope: <PR #/head sha or local base...HEAD>, <files reviewed>, <checks that could not run>
Verdict: REQUEST CHANGES | APPROVE WITH CONDITIONS | APPROVE   (P0: n, P1: n, P2: n, P3: n)
Summary: <2-3 sentences: what the change does and the main risk>

[P1] (blocking, confidence: high) <short title> — path/to/file.sql:42
Problem: <what is wrong and the condition that triggers it>
Impact: <which data, run, consumer or alert is affected>
Fix: <smallest safe change; a short ```suggestion``` or diff block when it helps>
Best practice: <the general rule behind it, one sentence>

Good: <optional, one line on something done well>
```

- Mark each finding `blocking` or `non-blocking`, and `confidence: high` or `medium`. Drop low-confidence guesses, or turn them into a `[Question]`.
- Label findings by priority and title, or `[BUG-1]`, `[DATA-1]` style ids. Do not use `#1`, `#2`: GitHub links those to issues and PRs.
- Critique the code, not the author. Explain why, so the author learns the rule.
- Report at most about 10 findings, highest priority first; summarize the rest in one line if they matter.

- **P0** data loss or corruption, secrets exposed, production outage, wrong results at broad scope.
- **P1** concrete correctness, runtime, access-wiring or severe performance defect; blocks merge.
- **P2** maintainability, data-quality or moderate performance risk worth fixing before merge.
- **P3** optional suggestion with a clear benefit. Questions about business intent are marked `[Question]`.

Recommendation: `REQUEST CHANGES` for any P0 or P1, `APPROVE WITH CONDITIONS` for open P2 items, otherwise `APPROVE`. Keep each finding to two or three short lines. If nothing is actionable, say so and name any check that could not run.

After the report, if the change has an open PR and findings still apply, offer to post them as inline PR comments. Post only after the user agrees, as comments without an approve or request-changes event, and skip findings already raised in existing threads.

## Installation

This skill is one folder with `SKILL.md`. Install it for any agent that reads Agent Skills (Claude Code, Cursor, Codex and others):

```bash
# All agents, global (recommended)
npx skills add BorisSlutski/skills/review-de -g -y

# Only the current project
npx skills add BorisSlutski/skills/review-de -y

# Manual copy from a clone of the repo
cp -r review-de ~/.claude/skills/review-de    # Claude Code
cp -r review-de ~/.cursor/skills/review-de    # Cursor
```

Restart the agent after installing. Update by running the same `npx skills add` command again. Remove with `npx skills remove review-de -g`, or delete the folder.

Requirements: a git checkout of the repository under review; `gh` authenticated for PR reviews; optional read-only query tools for data checks.
