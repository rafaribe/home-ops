# TrueNAS GUI certificate sync

Targets TrueNAS SCALE 25.10 at https://truenas.rafaribe.com on port 443.
The pod maps this hostname to 10.0.0.6 in cronjob.yaml. Update hostAliases if
the NAS address changes. The job checks
the certificate served there and sends the wildcard private key to that host.

## Before deploying

1. For a self-signed GUI, follow the one-time bootstrap below after Flux
   deploys the CronJob. Scheduled runs require trusted HTTPS.
2. Create a dedicated TrueNAS API key with certificate and system general
   read/write access and access to its own job status. Store it as the
   TRUENAS_APIKEY property of the truenas-cert-sync JSON secret in Akeyless.
   Grant the cluster store read access to that secret.
3. Reconcile through Flux. To run a check ahead of the daily schedule, run
   the following outside the scheduled window and with no pending GUI changes.

```sh
job="truenas-cert-sync-$(date +%s)"
kubectl -n network create job "$job" --from=cronjob/truenas-cert-sync
kubectl -n network logs -f "job/$job"
```

Rotation briefly restarts the GUI. TrueNAS automatically rolls back after
120 seconds unless the job verifies the new certificate and confirms it.
Expired imports with matching certmanager_ fingerprint names are removed.
If the serving certificate expires before sync succeeds, restore trusted
HTTPS manually before retrying. Monitor failed Jobs in network.

## One-time bootstrap

At the trusted TrueNAS console or over SSH with a verified host key, run

```sh
openssl s_client -connect 127.0.0.1:443 -servername truenas.rafaribe.com </dev/null 2>/dev/null |
  openssl x509 -noout -fingerprint -sha256
```

If the GUI only listens on a LAN address, replace 127.0.0.1 with that NAS
address. Verify the SHA-256 fingerprint independently before trusting it.
Use only the colon-separated value after the equals sign.

From the repo root, after Flux reconciliation and outside any active sync,
run

```sh
kubectl -n network wait --for=condition=Ready externalsecret/truenas-cert-sync --timeout=120s
bash kubernetes/apps/network/truenas-cert-sync/bootstrap.sh 'REPLACE_WITH_VERIFIED_FINGERPRINT'
```

Only this temporary Job accepts the pinned leaf for its first connection.
After the GUI restart it checks the new leaf, hostname and chain using
normal TLS verification before confirming. The scheduled CronJob never
receives the pin. The bootstrap Job expires one hour after completion.
