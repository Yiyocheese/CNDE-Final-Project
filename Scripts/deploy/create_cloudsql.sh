#!/usr/bin/env bash
# Create the shared MySQL 8.4 dev instance and the ev_oltp database.
# Safe to rerun: existing pieces are skipped.
#
# Usage:  bash Scripts/deploy/create_cloudsql.sh
# Then:   bash Scripts/deploy/authorize_ip.sh add <teammate-ip>   (once per person)
#         bash Scripts/deploy/add_db_user.sh <username>           (once per person)
#
# Who can run it: anyone granted roles/cloudsql.admin by grant_team_access.sh.
set -euo pipefail
source "$(dirname "$0")/_cloudsql_common.sh"

# grant_team_access.sh enables the API with owner rights. Teammates usually can't enable
# APIs, so a failure here is fine as long as the API is already on (the create below fails
# with a clear error if it isn't).
log "Project ${PROJECT_ID}: making sure the Cloud SQL Admin API is enabled."
"${GCLOUD[@]}" services enable sqladmin.googleapis.com 2>/dev/null \
  || log "Could not enable the API (needs owner rights); continuing, assuming it's already on."

if instance_exists; then
  log "Instance ${INSTANCE} already exists; skipping create."
else
  read_password ROOT_PASSWORD "Root password for ${INSTANCE} (store it in a password manager)"
  log "Creating ${INSTANCE} (${DB_VERSION}, ${TIER}, ${REGION}). This takes several minutes."
  # Flag choices:
  #   --edition=enterprise   shared-core tiers are Enterprise-only; the default edition can be
  #                          Enterprise Plus, which costs far more
  #   --no-backup            dev copy; the recovery path is re-running the loader from GCS
  #   --ssl-mode             reject unencrypted connections over the public IP
  #   --deletion-protection  a stray delete cannot drop the shared DB; teardown turns it off
  "${GCLOUD[@]}" sql instances create "${INSTANCE}" \
    --database-version="${DB_VERSION}" \
    --edition=enterprise \
    --tier="${TIER}" \
    --region="${REGION}" \
    --availability-type=zonal \
    --storage-type=SSD \
    --storage-size=10GB \
    --no-storage-auto-increase \
    --no-backup \
    --ssl-mode=ENCRYPTED_ONLY \
    --deletion-protection \
    --root-password="${ROOT_PASSWORD}"
  unset ROOT_PASSWORD
fi

create_database_if_missing "${DB_NAME}"

PUBLIC_IP="$("${GCLOUD[@]}" sql instances describe "${INSTANCE}" \
  --format='value(ipAddresses[0].ipAddress)')"
SERVICE_ACCOUNT="$("${GCLOUD[@]}" sql instances describe "${INSTANCE}" \
  --format='value(serviceAccountEmailAddress)')"
log "Done. Public IP: ${PUBLIC_IP}  (share privately; never commit it to the public repo)"
log "Instance service account: ${SERVICE_ACCOUNT}"
log "  Send it to the data bucket's owner to grant roles/storage.objectViewer on the bucket."
log "No networks are authorized yet. Next: authorize_ip.sh add <ip> for each teammate."
