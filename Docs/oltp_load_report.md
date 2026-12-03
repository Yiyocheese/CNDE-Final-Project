# OLTP Load Report: snapshot 2026-11-26

**Part B.** Evidence that Part A's clean snapshot loaded completely into the MySQL 8.4 OLTP
store on Cloud SQL, with every integrity rule enforced. Loaded 2026-12-02 (US Central).

## What was loaded

| Item | Value |
|---|---|
| Source | `gs://cnde-ev-raw-group3/clean/2026-11-26/` (19 CSVs from `Scripts/common/build_clean.py`) |
| Target | Cloud SQL for MySQL 8.4, Enterprise, `db-f1-micro`, us-central1; schema `ev_oltp` |
| Model | 18 tables, 3NF, per the OLTP EER diagram ([`erd.png`](erd.png)) |
| Path | Preflight → `gcloud sql import csv` into `ev_stage` → `03_load.sql` (typed upserts, one transaction) → `04_assertions.sql` |
| Rows | **312,353** in the snapshot's 18 table files (above the spec's 50,000-record threshold); the 312,303 in the nine tables below are verified row for row in `ev_oltp` |
| Import time | 19 files in about 6 minutes (Cloud SQL runs imports one at a time) |

Reproduce: [`Scripts/sql/README.md`](../Scripts/sql/README.md).

## 1. Preflight (before anything touched Cloud SQL)

`Scripts/load/preflight_clean_csv.py` on the downloaded snapshot: **PASSED.** Every header and
column order matched the staging tables, no Windows line endings, no value longer than its
`VARCHAR` limit, every code present in its lookup table, and all numeric ranges valid.

## 2. Row counts: bucket vs. OLTP

Every row in the bucket is in `ev_oltp`; nothing was dropped or duplicated by the load. The eight
small lookup tables and `ingestion_run` (50 rows) are listed in the `03_load.sql` load report.

| Table | In bucket CSV | In `ev_oltp` | Result |
|---|---:|---:|---|
| station | 91,750 | 91,750 | OK |
| station_port | 93,557 | 93,557 | OK |
| station_connector | 103,852 | 103,852 | OK |
| station_relation | 1,088 | 1,088 | OK |
| vehicle_registration | 6,120 | 6,120 | OK |
| electricity_price | 15,757 | 15,757 | OK |
| ev_network | 99 | 99 | OK |
| federal_agency | 29 | 29 | OK |
| state | 51 | 51 | OK |

![Row counts](oltp_load_counts.png)

## 3. Assertions (`04_assertions.sql`)

Error-level checks stop the script if they fail; warn-level checks are data facts.
The result grid sorts failures to the top, and the first row is a PASS, so all checks passed.

| Severity | Check | Expected | Actual | Result |
|---|---|---|---|---|
| error | census_division rows (EIA divisions) | 10 | 10 | PASS |
| error | expected_date only on planned (P) or temporarily unavailable (T) | 0 | 0 | PASS |
| error | lineage: fact rows point at a run of the right source | 0 | 0 | PASS |
| error | registrations: year range | 2016..current year | 2016..2025 | PASS |
| error | registrations: years with != 51 states x 12 fuels | 0 | 0 | PASS |
| error | state: 50 states + DC | 51 | 51 | PASS |
| error | station_relation pairs both exist (no dangling ids) | 0 | 0 | PASS |
| warn | states with 0 plug-in EVs in the latest year (rounding to 100) | 0 | 0 | PASS |
| warn | states with zero public L2/DCFC ports at available stations | 0 | 0 | PASS |
| warn | stations missing coordinates (share) | < 1% | 0.00% | PASS |
| warn | prices: state-months missing for a sector | 0 | 0 | PASS (below visible grid) |
| warn | stations with no port counts | 0 | 0 | PASS (below visible grid) |
| warn | residential price outside 5–60 cents/kWh | 0 | 0 | PASS (below visible grid) |

![Assertions](oltp_assertions.png)

On top of these, the schema itself enforces 20 foreign keys, 12 CHECK constraints, and
UNIQUE codes on the lookup tables, so orphans, duplicate keys, negative port counts, and
out-of-range coordinates or prices cannot be stored at all.

## 4. What this means for the analysis (deck-ready)

- **Station locations are complete.** 0.00% of 91,750 stations lack coordinates, so the map
  and any future sub-state analysis are not limited by missing locations.
- **Every state has some public supply.** All 51 have public Level 2 or DC fast ports at
  available stations, so the gap score ranks states by *degree* of shortage; no state is a
  divide-by-zero outlier.
- **Every state has measurable demand.** No state rounds to 0 plug-in EVs in 2025, despite
  the source rounding counts to the nearest 100.
- **Cost data is complete.** Every state has a residential price for every month and sector
  loaded, so the trailing 12-month cost component has no gaps.
- **Lineage is intact.** Every station, registration, and price row links to the ingestion
  run (source file, snapshot date, timestamps) it came from.

## Design choices worth defending

- **Staging, then typed upserts.** Cloud SQL's CSV import loads by position and keeps the
  header row, so the load checks each header first; a moved column stops the load instead of
  silently shifting data. Upserts make the load idempotent (a second run changes nothing).
- **Codes in, surrogate keys inside.** CSVs carry business codes (`E`, `public`, `L2`, `RES`);
  the 3NF tables use integer keys mapped through each lookup's UNIQUE code. Any code without a
  lookup row stops the load and is listed, so nothing is dropped silently.
- **One transaction.** A failure anywhere rolls the whole load back; `ev_oltp` is never half-loaded.
