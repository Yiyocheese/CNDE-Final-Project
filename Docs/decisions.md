# Decisions Log

One entry per decision. Change a locked decision only by team agreement, recorded here and in the next status update.

## D-001 Spatial grain: state (51 rows) — LOCKED 2026-11-18
Only grain shared by all three sources. Finer grain is future work.

## D-002 Analytical layer — PENDING K5 (Part C, Thu 11/19)
Test: Databricks Free Edition workspace → SQL warehouse → connect Tableau Desktop (student license) with a personal access token.

| Step | Result | Notes |
|---|---|---|
| Free Edition workspace created (owner: Part C) | | |
| Personal access token can be created | | |
| SQL warehouse host / HTTP path available | | |
| Tableau Databricks connector connects | | |
| Query on a test table returns rows | | |

Outcome (choose one): **live** connection / **extract** (export Gold to CSV/Parquet → Tableau extract) / **Snowflake** (only if TA rejects extracts).
Decision: _TBD_  Date: _TBD_  Evidence: screenshot in `Docs/`.

## D-003 Instructor/TA answers (ADM-03)
K1 email sent: _date_. Paste answers when received.

| # | Question | Answer | Date |
|---|---|---|---|
| 1 | Written approval of the EV pivot | | |
| 2 | Milestone 4 expectations given our status | | |
| 3 | Exact Week 10 due date | | |
| 4 | Final-project generative AI policy | | |
| 5 | Databricks Free Edition replaces Community Edition | | |
| 6 | What may live in the public repo | | |
| 7 | Packaged Tableau workbook + recorded demo = "live dashboard"? | | |
| 8 | Which rubric weights apply (Sec. 7 vs. Sec. 8) | | |

## D-004 OLTP engine and hosting: MySQL 8.4 on Cloud SQL — DECIDED 2026-12-02 (team)
Replaces the plan's local PostgreSQL. Read "PostgreSQL" in the 3-Week MVP Plan as MySQL.

| Aspect | Choice | Why |
|---|---|---|
| Engine | MySQL 8.4 (InnoDB) | Approved alternative in the spec (B. Core Relational Store); team uses MySQL Workbench. 8.4 not 8.0: Cloud SQL bills extended support for 8.0 from 2027-01-01 |
| Shared dev database | Cloud SQL `cnde-ev-oltp`: Enterprise edition, `db-f1-micro`, us-central1, zonal, 10 GB, SSL required, public IP with per-person `/32` authorized networks, deletion protection | One database everyone can query; ~$9/month prorated from Part B's trial credit (team-approved exception to the free-first rule) |
| Projects | Instance in Part B's GCP project (owner: Avinash); data stays in Part A's bucket `gs://cnde-ev-raw-group3` | Avoids blocking on cross-project IAM for every step; the instance service account has read-only access to the bucket |
| Team access | `roles/cloudsql.admin` + `roles/browser` per teammate (`Scripts/deploy/grant_team_access.sh`), never `roles/owner`; one MySQL user each | Teammates self-serve IPs and users; only the owner can change IAM |
| Reproduction and CI | Local `mysql:8.4` container runs the same `Scripts/sql/` files; CI never connects to Cloud SQL | Graders reproduce on their own free accounts |
| Teardown | `teardown_cloudsql.sh` after the video (12/9), then `grant_team_access.sh revoke` | A stopped instance still bills disk and IP |

## D-005 OLTP load design — DECIDED 2026-12-02 (Part B)
Clean CSVs from a **dated** `clean/YYYY-MM-DD/` folder (never `latest/`) → `gcloud sql import csv`
into text staging (`ev_stage`) → `03_load.sql` checks every header, maps codes to surrogate keys,
and upserts in one transaction → `04_assertions.sql`. Idempotent (a rerun changes nothing);
upsert-only (rows that vanish upstream are not deleted; rebuild with `01_ddl.sql`).
First load: snapshot 2026-11-26, 312,353 rows, all checks passed. Evidence: `Docs/oltp_load_report.md`.
