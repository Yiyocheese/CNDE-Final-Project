#!/usr/bin/env bash
# Manage which IPs can reach the instance's public IP.
#
# Usage:  bash Scripts/deploy/authorize_ip.sh list
#         bash Scripts/deploy/authorize_ip.sh add 203.0.113.7
#         bash Scripts/deploy/authorize_ip.sh add-me            (detects your current public IP)
#         bash Scripts/deploy/authorize_ip.sh remove 203.0.113.7
#
# Why a script: 'gcloud sql instances patch --authorized-networks' REPLACES the whole list,
# so adding one person by hand silently locks everyone else out. This merges instead.
# Only single hosts (/32) are accepted; 0.0.0.0/0 is refused on purpose.
set -euo pipefail
source "$(dirname "$0")/_cloudsql_common.sh"

ACTION="${1:-list}"
ARG="${2:-}"

current_networks() {
  # gcloud's value() format joins list items with ';'
  "${GCLOUD[@]}" sql instances describe "${INSTANCE}" \
    --format='value(settings.ipConfiguration.authorizedNetworks[].value)' | tr ';' '\n' | sed '/^$/d'
}

normalize_ip() {
  # Accepts "a.b.c.d" or "a.b.c.d/32"; prints "a.b.c.d/32" or exits.
  local raw="$1" ip prefix
  ip="${raw%/*}"
  prefix="32"
  [[ "${raw}" == */* ]] && prefix="${raw#*/}"
  if [[ "${prefix}" != "32" ]]; then
    echo "ERROR: only single hosts (/32) are allowed, got /${prefix}." >&2; exit 1
  fi
  if ! [[ "${ip}" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
    echo "ERROR: '${raw}' is not an IPv4 address." >&2; exit 1
  fi
  local octet
  for octet in "${BASH_REMATCH[@]:1}"; do
    if (( 10#${octet} > 255 )); then echo "ERROR: '${raw}' has an octet over 255." >&2; exit 1; fi
  done
  if [[ "${ip}" == "0.0.0.0" ]]; then
    echo "ERROR: 0.0.0.0 would open the database to the internet. Refused." >&2; exit 1
  fi
  echo "${ip}/32"
}

apply_networks() {
  # $@ = full desired list
  if (( $# == 0 )); then
    log "Clearing all authorized networks."
    "${GCLOUD[@]}" sql instances patch "${INSTANCE}" --clear-authorized-networks
  else
    local joined
    joined="$(IFS=,; echo "$*")"
    log "Setting authorized networks to: ${joined}"
    "${GCLOUD[@]}" sql instances patch "${INSTANCE}" --authorized-networks="${joined}"
  fi
}

require_instance

case "${ACTION}" in
  list)
    current_networks
    ;;
  add|add-me)
    if [[ "${ACTION}" == "add-me" ]]; then
      ARG="$(curl -fsS --max-time 10 https://api.ipify.org)"
      log "Detected your public IP as ${ARG} (if you're on a VPN, this is the VPN's IP)."
    fi
    [[ -n "${ARG}" ]] || { echo "Usage: $0 add <ip>" >&2; exit 1; }
    NEW="$(normalize_ip "${ARG}")"
    mapfile -t LIST < <(current_networks)
    for n in "${LIST[@]}"; do
      if [[ "${n}" == "${NEW}" ]]; then log "${NEW} is already authorized."; exit 0; fi
    done
    apply_networks "${LIST[@]}" "${NEW}"
    ;;
  remove)
    [[ -n "${ARG}" ]] || { echo "Usage: $0 remove <ip>" >&2; exit 1; }
    OLD="$(normalize_ip "${ARG}")"
    mapfile -t LIST < <(current_networks)
    KEEP=()
    for n in "${LIST[@]}"; do [[ "${n}" == "${OLD}" ]] || KEEP+=("${n}"); done
    if (( ${#KEEP[@]} == ${#LIST[@]} )); then log "${OLD} was not in the list."; exit 0; fi
    apply_networks "${KEEP[@]}"
    ;;
  *)
    echo "Usage: $0 {list|add <ip>|add-me|remove <ip>}" >&2; exit 1
    ;;
esac
