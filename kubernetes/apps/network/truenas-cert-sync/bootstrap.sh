#!/usr/bin/env bash
set -euo pipefail

pin=${1:?Pass the SHA-256 fingerprint verified at the TrueNAS console}
if [[ ! $pin =~ ^([A-F0-9]{2}:){31}[A-F0-9]{2}$ ]]; then
  echo 'Expected a colon-separated uppercase SHA-256 fingerprint' >&2
  exit 1
fi
job="truenas-bootstrap-$(date +%s)"
kubectl -n network create job "$job" --from=cronjob/truenas-cert-sync --dry-run=client -o json |
  kubectl patch --local -f - --type=json -p="[
    {\"op\":\"add\",\"path\":\"/spec/template/spec/containers/0/env\",\"value\":[{\"name\":\"BOOTSTRAP_SHA256\",\"value\":\"$pin\"}]},
    {\"op\":\"add\",\"path\":\"/spec/ttlSecondsAfterFinished\",\"value\":3600}
  ]" -o yaml |
  kubectl -n network create -f -
for ((attempt=0; attempt<90; attempt++)); do
  status=$(kubectl -n network get job "$job" -o jsonpath='{.status.conditions[?(@.status=="True")].type}')
  case "$status" in
    *Complete*) kubectl -n network logs "job/$job"; exit 0 ;;
    *Failed*) kubectl -n network logs "job/$job"; exit 1 ;;
  esac
  sleep 3
done
echo "Check status of job/$job" >&2
exit 1
