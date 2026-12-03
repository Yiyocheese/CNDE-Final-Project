# Cloud SQL (shared MySQL 8.4 dev database)

Shared team instance for day-to-day work in MySQL Workbench. CI and the README
reproduction path use the local `mysql:8.4` container instead; nothing in CI
connects to Cloud SQL.

| Setting | Value |
|---|---|
| Instance | `cnde-ev-oltp` (us-central1, Enterprise, db-f1-micro, zonal, 10 GB SSD) |
| Database | `ev_oltp` (real load) + `scratch_<username>` per person (experiments, DML demos) |
| Access | Public IP, authorized `/32` per person, SSL required |
| Cost | ~$9/month prorated, from the GCP trial credit |

## One-time setup (GCP owner)

Run from the repo root with `bash` (files committed through the GitHub API are not marked executable).

```bash
gcloud config set project <PROJECT_ID>
bash Scripts/deploy/create_cloudsql.sh            # prompts for root password; prints public IP
bash Scripts/deploy/authorize_ip.sh add <ip>      # once per teammate
bash Scripts/deploy/add_db_user.sh <username>     # once per teammate; they type their own password
```

`authorize_ip.sh` merges into the existing list. Do not use
`gcloud sql instances patch --authorized-networks` by hand: it replaces the whole
list and locks everyone else out. `0.0.0.0/0` is refused.

## Connecting with MySQL Workbench (each teammate)

1. Send the GCP owner your public IP (search "what is my IP"). If it changes
   (new Wi-Fi, campus vs. home), ask for `authorize_ip.sh add` again.
2. New connection: Hostname = instance public IP (shared privately), Port = 3306,
   Username = your own user, Default Schema = `ev_oltp`.
3. SSL tab: Use SSL = **Require**.
4. Write experiments in `scratch_<username>`, not `ev_oltp`.

If Workbench warns about an unsupported server version, choosing "Continue Anyway"
is generally fine for this use.

## Teardown (after the video is recorded)

```bash
bash Scripts/deploy/teardown_cloudsql.sh          # asks you to type the instance name
```

Deletes the instance and all data. The DDL is in `Scripts/sql/` and the raw data
is in GCS, so it can be rebuilt.
