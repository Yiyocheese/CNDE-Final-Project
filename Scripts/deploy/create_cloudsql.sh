#!/usr/bin/env bash
# Create the shared MySQL 8.4 dev instance and the ev_oltp database.
# Safe to rerun: existing pieces are skipped.
#
# Usage:  bash Scripts/deploy/create_cloudsql.sh
# Then:   bash Scripts/deploy/authorize_ip.sh add <teammate-ip>   (once per person)
#         bash Scripts/deploy/add_db_user.sh <username>           (once per person)
#
# Who runs it: the GCP platform owner (Norah). Needs Cloud SQL Admin on the project.
set -euo pipefail
source "$(dirname "$0")/_cloudsql_common.sh"

log "Project ${PROJECT_ID}: enabling the Cloud SQL Admin API (no-op if already on)."
"${GCLOUD[@]}" services enable sqladmin.googleapis.com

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
log "Done. Public IP: ${PUBLIC_IP}  (share privately; never commit it to the public repo)"
log "No networks are authorized yet. Next: authorize_ip.sh add <ip> for each teammate."
