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
kubectl -n network logs -f "job/$job" --pod-running-timeout=120s
kubectl -n network wait --for=condition=complete "job/$job" --timeout=30s
