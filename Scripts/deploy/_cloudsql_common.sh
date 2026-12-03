#!/usr/bin/env bash
# Shared settings for the Cloud SQL scripts. Sourced, not run directly.
# Override any value with an env var, e.g. INSTANCE=my-test bash Scripts/deploy/create_cloudsql.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-us-central1}"          # GCS always-free region; keep everything here
INSTANCE="${INSTANCE:-cnde-ev-oltp}"
DB_NAME="${DB_NAME:-ev_oltp}"
TIER="${TIER:-db-f1-micro}"              # shared core, ~$9/month with 10 GB disk
DB_VERSION="${DB_VERSION:-MYSQL_8_4}"    # not 8.0: paid extended support from 2027-01-01

if [[ -z "${PROJECT_ID}" ]]; then
  echo "ERROR: set PROJECT_ID or run 'gcloud config set project <id>'." >&2
  exit 1
fi

# --quiet skips gcloud's interactive "Do you want to continue?" prompts;
# the scripts do their own confirmation where it matters (teardown).
GCLOUD=(gcloud --project="${PROJECT_ID}" --quiet)

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }

instance_exists() {
  "${GCLOUD[@]}" sql instances describe "${INSTANCE}" --format="value(name)" >/dev/null 2>&1
}

require_instance() {
  if ! instance_exists; then
    echo "ERROR: instance ${INSTANCE} not found in ${PROJECT_ID}. Run create_cloudsql.sh first." >&2
    exit 1
  fi
}

database_exists() {
  "${GCLOUD[@]}" sql databases describe "$1" --instance="${INSTANCE}" >/dev/null 2>&1
}

create_database_if_missing() {
  local db="$1"
  if database_exists "${db}"; then
    log "Database ${db} already exists; skipping."
  else
    log "Creating database ${db}."
    "${GCLOUD[@]}" sql databases create "${db}" --instance="${INSTANCE}" \
      --charset=utf8mb4 --collation=utf8mb4_0900_ai_ci
  fi
}

read_password() {
  # Reads a password twice without echoing it; result goes in the variable named by $1.
  local __var="$1" prompt="$2" p1 p2
  read -rsp "${prompt}: " p1; echo
  read -rsp "Repeat: " p2; echo
  if [[ "${p1}" != "${p2}" ]]; then echo "ERROR: passwords do not match." >&2; exit 1; fi
  if (( ${#p1} < 12 )); then echo "ERROR: use at least 12 characters." >&2; exit 1; fi
  printf -v "${__var}" '%s' "${p1}"
}
