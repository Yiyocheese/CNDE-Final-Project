# Part B Handoff: Cloud SQL Access and Remaining OLTP Work

**From:** Avinash (Part B owner, Cloud SQL project owner) · **Date:** 2026-12-02 · **Feature freeze:** Sun 12/6

## Where things stand

Done and merged: Cloud SQL instance and access scripts, the 3NF MySQL schema from the ERD, the
GCS-to-Cloud SQL load, and integrity checks. The real snapshot (312,353 rows) is loaded and every
check passed: see [`oltp_load_report.md`](oltp_load_report.md). What is left is split in two below
so neither teammate waits on the other.

| | Teammate 1: Load and integrity (B2) | Teammate 2: SQL demos and docs (B1/B3) |
|---|---|---|
| Focus | Same SQL running locally and in CI on fixtures; numbers for Part C | DML and analytics scripts; ERD and tradeoff write-up |
| Effort | about 6 hours | about 6–7 hours |
| Due | Thu 12/3 (CI green), Fri 12/4 (reconciliation) | Thu 12/3 (05, 06), Fri 12/4 (docs) |
| Depends on | Nothing | Nothing (data is already loaded) |

---

## Part 1. Get access (both teammates, about 15 minutes)

Avinash already granted your Google account Cloud SQL Admin on the Cloud SQL project. Ask him
privately (team chat, never the repo) for two values: the **project ID** and the **instance IP**.

**1. Check the grant.** Sign in to [console.cloud.google.com](https://console.cloud.google.com)
with the exact Google account Avinash granted. Open the project picker (top left), choose
**All**, and select the Cloud SQL project. Go to **SQL** → you should see `cnde-ev-oltp`.
Not there? You are likely signed in with a different Google account (check the avatar).

**2. Open Cloud Shell** (the `>_` icon, top right) and get the repo:

```bash
gcloud config set project <PROJECT_ID>
cd ~ && rm -rf CNDE-Final-Project
git clone https://github.com/avinashsriram1/CNDE-Final-Project.git
cd CNDE-Final-Project
```

**3. Find your laptop's public IP.** On your **laptop** (not Cloud Shell), open
[api.ipify.org](https://api.ipify.org). Use the IPv4 number (like `73.45.120.18`). Turn off any
VPN first.

**4. Authorize your IP and create your database user** (back in Cloud Shell):

```bash
bash Scripts/deploy/authorize_ip.sh add <YOUR_LAPTOP_IP>
bash Scripts/deploy/authorize_ip.sh list          # your IP plus teammates' should be listed
bash Scripts/deploy/add_db_user.sh <yourname>     # lowercase, e.g. marwa; you choose the password
```

Use `add <ip>`, not `add-me`, in Cloud Shell (`add-me` would authorize Cloud Shell's own IP).
`add_db_user.sh` also creates your personal schema `scratch_<yourname>`.

**5. Connect with MySQL Workbench** ([download](https://dev.mysql.com/downloads/workbench/)):
- New connection: Hostname = **instance IP**, Port = `3306`, Username = your user,
  Default Schema = `ev_oltp`. **SSL tab:** Use SSL = **Require**.
- Edit → Preferences → SQL Editor: **DBMS connection read timeout** = `600`, then reconnect.
- If Workbench warns about an unsupported server version, click **Continue Anyway**.

No Workbench? Console → SQL → `cnde-ev-oltp` → **Cloud SQL Studio** works in the browser
(database `ev_oltp`, your user and password) and needs no IP authorization.

**6. Verify:**

```sql
SELECT COUNT(*) FROM ev_oltp.station;   -- 91750
```

**Troubleshooting:** a timeout means your IP changed (new Wi-Fi, campus vs. home): re-check
api.ipify.org and rerun `authorize_ip.sh add`. "Access denied for user" means the password:
rerun `add_db_user.sh <yourname>` to reset it.

## Part 2. Rules for the shared database

- **Never run `01_ddl.sql`, `02_staging.sql`, or `03_load.sql` on Cloud SQL** without telling
  the team. `01_ddl.sql` drops every table and the loaded data.
- Experiments go in `scratch_<yourname>`. In `ev_oltp`, only run SELECTs, or DML inside a
  transaction that ends in `ROLLBACK`.
- Never add `0.0.0.0/0` or share a password. No IPs, passwords, or emails in the repo.
- Git: branch per task (`b/<task>`), small commits under **your own** GitHub account (grades use
  commit history), PR with one review, add a row to `AI_USAGE.md` for any Claude help.

---

## Part 3. Teammate 1: Load and integrity (B2)

Goal: the exact SQL in `Scripts/sql/` runs locally and in GitHub Actions against `mysql:8.4` on
small fixture CSVs, so CI proves the schema and load work (rubric Category 4; PRO-05). Then give
Part C the OLTP numbers to reconcile against Silver (PRO-06).

| # | Task | Done when |
|---|---|---|
| T1-1 | `Scripts/tests/make_fixtures.py`: from a downloaded snapshot, write small CSVs to `Scripts/tests/fixtures/clean/` with the same 19 file names and headers. Keep **all** lookup rows, all 51 states, the 3 `ingestion_run` rows, and **all** of `vehicle_registration` (191 KB; the "51 states x 12 fuels" check needs every row). Sample about 200 stations across all states and statuses (E, P, T; public and private), then keep only *their* ports, connectors, relations (both ends in the sample), networks, and agencies. Prices: last 12 months only. | Fixtures under 1 MB total; `preflight_clean_csv.py` passes on them |
| T1-2 | Run it in Cloud Shell on the real snapshot and commit the fixtures. (`mkdir -p /tmp/snap && gcloud storage cp "gs://cnde-ev-raw-group3/clean/2026-11-26/*.csv" /tmp/snap/`) | Fixtures committed |
| T1-3 | `Scripts/load/load_local.sh <csv_folder>`: runs `01` → `02` → `LOAD DATA LOCAL INFILE` per file → `03` → `04` against `DB_HOST`/`DB_PORT`/`DB_USER`/`DB_PASSWORD`. The LOAD DATA must copy Cloud SQL's import exactly (see the prompt). | Exits 0 on fixtures; non-zero on a broken copy |
| T1-4 | Add a `mysql:8.4` service to `Docker/docker-compose.yml` (coordinate with Part D, who owns it). Update `Docker/.env.example`: replace the `POSTGRES_*` block with blank `DB_*` variables. | `docker compose up` + `load_local.sh` works on a fresh clone |
| T1-5 | CI: a job in `.github/workflows/ci.yml` (coordinate with Part D; do not rename `lint-and-test`) that starts `mysql:8.4`, runs `load_local.sh` on the fixtures, and a pytest that asserts a deliberately broken fixture fails. | Green on main; red on a broken fixture |
| T1-6 | `Scripts/sql/07_reconciliation.sql`: per state, total stations, gap-universe stations (available, public), public L2 and DCFC ports, plug-in EVs 2025, trailing 12-month residential price. Run on Cloud SQL, export to `Docs/reconciliation_oltp_2026-11-26.csv`, send to Part C. | Part C confirms Silver/Gold counts match |

## Part 4. Teammate 2: SQL demos and docs (B1/B3)

Goal: show DDL/DML/aggregations/window functions (rubric Category 3) and defend the OLTP design.

| # | Task | Done when |
|---|---|---|
| T2-1 | `Scripts/sql/05_dml_demo.sql`: INSERT, UPDATE, DELETE, an upsert, a cascade delete (demo station with ports and connectors → delete station → children gone), and constraint violations failing on purpose (CHECK `port_count = 0`, FK to a missing state, duplicate UNIQUE code). Runs on `ev_oltp` inside `START TRANSACTION … ROLLBACK` with obviously fake ids (e.g. `station_id = 999000001`). | Runs on Cloud SQL; afterwards `ev_oltp` row counts are unchanged |
| T2-2 | `Scripts/sql/06_analytics.sql`: each query starts with the business question it answers. Must include LAG (year-over-year EV growth), RANK (states by EVs per public port), cumulative SUM (ports by open year, with the survivorship caveat), PERCENT_RANK (gap-score components), plus GROUP BY aggregations. Finish with the gap score and decision gates (definitions in the prompt). | Runs on Cloud SQL in seconds; top-10 screenshot in `Docs/`; numbers sent to Part C for the W3-3 number check |
| T2-3 | Upload `erd.png` to `Docs/` (if not already there). Note in `Docs/architecture_tradeoffs.md` what the DDL adds beyond the diagram: index `ix_station_gap`, `ON DELETE CASCADE` on the station child tables, and three extra CHECKs (price ≤ 100, `period_month` is the 1st, `finished_at ≥ started_at`). | Image in `Docs/` |
| T2-4 | `Docs/architecture_tradeoffs.md`, OLTP side (MOD-09): why 3NF here, constraints as the first data-quality layer, surrogate keys vs. codes, staging + idempotent upserts, Cloud SQL vs. local container, and an OLTP-vs-OLAP comparison table. Part C adds the Medallion side. | Merged; Part C reviewed |
| T2-5 | README: replace the PostgreSQL references (architecture sketch, CI line, Scripts table) with MySQL 8.4 on Cloud SQL plus the local container; link `Scripts/sql/README.md`. | Merged |

---

## Part 5. Claude prompts

Use the team's Claude Project so it has the project instructions. Paste the whole block as your
first message. Claude's sandbox can clone the public repo and run a local MySQL, but it cannot
read the GCS bucket or Cloud SQL: run those steps yourself in Cloud Shell or Workbench and paste
results back.

### Teammate 1 prompt

```text
I'm taking over Part B's load-and-integrity work (B2) on our CNDE EV Charging Gap Analysis
project from Avinash. Please work from the current repo, not from memory.

Context (newer than parts of the project instructions; trust this where they differ):
- OLTP is MySQL 8.4 on Cloud SQL, instance cnde-ev-oltp, in Avinash's GCP project (he is the
  Cloud SQL owner, not Norah). Data comes from Part A's bucket gs://cnde-ev-raw-group3/clean/
  2026-11-26/ (19 CSVs). The real snapshot is already loaded and all checks passed.
- Repo: https://github.com/avinashsriram1/CNDE-Final-Project (main). Read first:
  Docs/part_b_handoff.md (Part 3 is my task list), Scripts/sql/README.md,
  Scripts/sql/01_ddl.sql to 04_assertions.sql, Scripts/load/import_clean_from_gcs.sh,
  Scripts/load/preflight_clean_csv.py, Scripts/common/cleaning.py, .github/workflows/ci.yml,
  Scripts/tests/test_repo_hygiene.py, Docker/.env.example.

Goal: tasks T1-1 to T1-6 in Docs/part_b_handoff.md. Key constraints:
1. The local load must copy Cloud SQL's import exactly: LOAD DATA LOCAL INFILE ... INTO TABLE
   ev_stage.stg_<name> CHARACTER SET utf8mb4 FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
   ESCAPED BY '"' LINES TERMINATED BY '\n', with NO "IGNORE 1 LINES": 03_load.sql expects the
   header row in staging and checks it. Run 02_staging.sql before each load.
2. LOAD DATA LOCAL needs local_infile on the server and --local-infile=1 on the client. GitHub
   Actions service containers cannot take command arguments, so enable it with
   SET GLOBAL local_infile = 1 as root after the container is healthy.
3. Fixtures must keep referential integrity (children only for sampled stations, relation pairs
   with both ends sampled, networks/agencies that sampled stations use) and must keep ALL
   vehicle_registration rows, all lookups, all 51 states, and ingestion_run, or 04_assertions.sql
   fails. Total fixtures under 1 MB (hygiene test blocks files over 5 MB).
4. CI never connects to Cloud SQL. Don't rename the lint-and-test job. Don't change the
   behaviour of 01-04; if you find a bug in them, tell me before changing anything.
5. 07_reconciliation.sql gap universe: station_status 'E', access_type 'public', ports at
   charging levels with counts_as_public_supply = TRUE (L2, DCFC); demand = vehicle fuel types
   with is_plug_in = TRUE in the latest year; price = residential (RES) average over the last
   12 months available.

How to work: clone the repo in your sandbox, install MySQL 8 (apt-get install mysql-server),
and test everything end to end before giving me files, including a broken fixture that must make
the load fail. Your sandbox can't reach GCS, so make_fixtures.py must take a folder path; I'll
run it in Cloud Shell on the real snapshot. Then give me the files and the exact git commands to
commit them on a branch b/ci-oltp-load under my own account. Short answers first; ask me at
most one question at a time.
```

### Teammate 2 prompt

```text
I'm taking over Part B's SQL demos and documentation (B1/B3) on our CNDE EV Charging Gap
Analysis project from Avinash. Please work from the current repo, not from memory.

Context (newer than parts of the project instructions; trust this where they differ):
- OLTP is MySQL 8.4 on Cloud SQL, instance cnde-ev-oltp, in Avinash's GCP project (he is the
  Cloud SQL owner, not Norah). The full 2026-11-26 snapshot is loaded in schema ev_oltp
  (91,750 stations, 93,557 station_port rows, 6,120 registrations, 15,757 prices); all checks
  passed. I connect with MySQL Workbench; I have my own scratch schema scratch_<myname>.
- Repo: https://github.com/avinashsriram1/CNDE-Final-Project (main). Read first:
  Docs/part_b_handoff.md (Part 4 is my task list), Scripts/sql/README.md, Scripts/sql/01_ddl.sql
  (the schema; follow its table and column names exactly), Docs/oltp_load_report.md,
  Docs/decisions.md (D-004, D-005), README.md.

Goal: tasks T2-1 to T2-5 in Docs/part_b_handoff.md. Key requirements:
1. 05_dml_demo.sql runs on the shared ev_oltp inside START TRANSACTION ... ROLLBACK with fake
   ids (station_id 999000001+), and must leave every row count unchanged. Put the deliberate
   constraint violations in a clearly marked last section and tell me how to run it in
   Workbench (each failing statement stops a script unless "continue on error" is toggled on).
   Show the cascade: insert a demo station with ports and connectors, delete it, prove the
   children are gone, all before the ROLLBACK.
2. 06_analytics.sql: every query opens with a comment stating the business question. Use CTEs.
   Definitions (from the team plan, gap score v0), per state:
   - supply: ports at stations with status 'E' and access 'public', at charging levels where
     counts_as_public_supply = TRUE (L2 and DCFC); DCFC separately.
   - demand: vehicle_count for fuel types with is_plug_in = TRUE, latest year (2025).
   - pressure = EVs / GREATEST(public ports, 1); fast gap = EVs / GREATEST(DCFC ports, 1);
     growth = 3-year CAGR of plug-in EVs 2022 to 2025; cost = average residential (RES)
     price over the latest 12 months.
   - each component -> PERCENT_RANK across the 51 states; score = 100 * (0.40*pressure +
     0.25*fast_gap + 0.25*growth + 0.10*(1 - cost)); gates: >= 75 build now, 50-75 pilot,
     < 50 deprioritize.
   Also: LAG year-over-year plug-in growth by state, RANK states by EVs per public port,
   cumulative SUM of public ports by open year for a chosen state (note: closed stations are
   absent, so history undercounts), and one aggregation by census division. Part C's Gold
   layer is the source of truth for the gap score; my version is the OLTP cross-check and its
   numbers should match theirs.
3. architecture_tradeoffs.md (OLTP side): 3NF and why, constraints as the first quality layer,
   surrogate keys vs. codes, staging + idempotent upsert load, Cloud SQL shared instance vs.
   local container, and an OLTP-vs-OLAP comparison table. Executive-readable, tied to the
   decision (where to build next). Leave a clearly marked section for Part C's Medallion side.
4. README: replace PostgreSQL references with MySQL 8.4 on Cloud SQL + local mysql:8.4
   container; don't touch other parts' sections beyond that.

How to work: clone the repo in your sandbox, install MySQL 8 (apt-get install mysql-server),
apply 01_ddl.sql, insert a small set of synthetic rows (all lookups, a few states, stations,
ports, registrations 2022-2025, prices), and test 05 and 06 there before giving them to me.
Your sandbox can't reach Cloud SQL; I'll run the final scripts in Workbench and paste results
back. Then give me the files and the exact git commands to commit them on a branch
b/oltp-sql-demos under my own account. Short answers first; ask me at most one question at a time.
```
