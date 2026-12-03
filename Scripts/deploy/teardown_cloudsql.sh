#!/usr/bin/env bash
# Permanently delete the Cloud SQL instance and ALL data in it.
# Run after the video is recorded. Stopping instead saves almost nothing:
# a stopped instance still bills its disk and public IP.
#
# Recovery if needed later: rerun create_cloudsql.sh, apply Scripts/sql/01_ddl.sql,
# rerun the loader from the dated GCS snapshot. Note that a deleted instance's
# name may not be reusable for a while; set INSTANCE=<new-name> if create fails.
set -euo pipefail
source "$(dirname "$0")/_cloudsql_common.sh"

require_instance
echo "This deletes ${INSTANCE} in project ${PROJECT_ID}, including every schema and table."
read -rp "Type the instance name to confirm: " ANSWER
if [[ "${ANSWER}" != "${INSTANCE}" ]]; then echo "Aborted."; exit 1; fi

log "Turning off deletion protection."
"${GCLOUD[@]}" sql instances patch "${INSTANCE}" --no-deletion-protection
log "Deleting ${INSTANCE}."
"${GCLOUD[@]}" sql instances delete "${INSTANCE}"
log "Deleted. Check the billing page for any remaining Cloud SQL line items."
