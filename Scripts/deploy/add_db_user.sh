#!/usr/bin/env bash
# Create (or reset the password of) one teammate's MySQL user, plus a personal
# scratch schema for DML demos and experiments, so nobody edits ev_oltp by accident.
#
# Usage:  bash Scripts/deploy/add_db_user.sh <username>     e.g. add_db_user.sh marwa
# Each person picks their own password when the script prompts; nobody shares one.
set -euo pipefail
source "$(dirname "$0")/_cloudsql_common.sh"

USERNAME="${1:?Usage: add_db_user.sh <username>}"
if ! [[ "${USERNAME}" =~ ^[a-z][a-z0-9_]{1,31}$ ]]; then
  echo "ERROR: username must be lowercase letters, digits, underscore; 2-32 chars." >&2; exit 1
fi
if [[ "${USERNAME}" == "root" ]]; then
  echo "ERROR: manage root in the Cloud SQL console, not here." >&2; exit 1
fi

require_instance
read_password DB_PW "Password for ${USERNAME}"

if "${GCLOUD[@]}" sql users list --instance="${INSTANCE}" --format='value(name)' \
    | grep -qx "${USERNAME}"; then
  log "User ${USERNAME} exists; resetting password."
  "${GCLOUD[@]}" sql users set-password "${USERNAME}" --host=% \
    --instance="${INSTANCE}" --password="${DB_PW}"
else
  log "Creating user ${USERNAME}@%."
  "${GCLOUD[@]}" sql users create "${USERNAME}" --host=% \
    --instance="${INSTANCE}" --password="${DB_PW}"
fi
unset DB_PW

create_database_if_missing "scratch_${USERNAME}"
log "Done. ${USERNAME} can connect once their IP is authorized (authorize_ip.sh add <ip>)."
