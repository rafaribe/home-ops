# Per-application Kopiur repositories

The rollout tool edits Flux Kustomizations locally. Use the normal GitOps
workflow to deploy each phase. Existing apps stay on the shared repository
until cutover. The original SnapshotPolicy and ClusterRepository remain
available for historical snapshots. There is no automatic history copy.

## Storage and credentials

Export a dedicated `truenas.rafaribe.com:/mnt/tank/kopia` dataset to the
cluster. It must allow subdirectory mounts. Keep it outside the shared
repository. Each app mounts only its own namespace/app directory.

Keep the Akeyless `kopiur` field `KOPIUR_KOPIA_PASSWORD` recoverable and
stable. The ExternalSecret template derives the password from that seed
and the exact namespace/app path. Changing any of these inputs changes
the password. Back up the seed independently before provisioning. Each
target Secret contains only the derived password. Review directory access
separately because multiple movers can share a numeric UID.

## Pilot and migration

From the repository root, use Python 3 with PyYAML. Start with one app
that has data and a working backup. For example, for Bazarr run

```sh
python3 scripts/kopiur-repositories.py check
python3 scripts/kopiur-repositories.py directories downloads/bazarr
```

Review and run the printed commands on TrueNAS SCALE. They create missing
directories only and check ownership and permissions. Confirm the pod UID
can write over NFS. Verify source permissions separately for apps with
existing permission failures. Fix empty source volumes before migrating.

```sh
python3 scripts/kopiur-repositories.py stage downloads/bazarr
```

Deploy this change. Check the ExternalSecret, Repository and Maintenance
in the app namespace. Confirm the Repository is Ready and its server path
and owner are correct. The existing hourly schedule is still active on
TrueNAS. Create a test snapshot using the new policy.

```sh
kubectl create -f - <<'YAML'
apiVersion: kopiur.home-operations.com/v1alpha1
kind: Snapshot
metadata:
  generateName: bazarr-test-
  namespace: downloads
spec:
  deletionPolicy: Retain
  policyRef:
    name: bazarr-isolated
YAML
```

Confirm nonzero expected content and zero file errors. Restore into an
isolated test volume and check application data before switching. Avoid
switching during an active restore or scheduled backup.

```sh
python3 scripts/kopiur-repositories.py cutover downloads/bazarr
```

Deploy and verify the next scheduled snapshot targets the new Repository.
Cutover also disables repository creation and updates the PVC populator
where one exists. It does not replace existing PVCs. To switch schedules
and future restores back, deploy the result of

```sh
python3 scripts/kopiur-repositories.py rollback downloads/bazarr
```

Rollback leaves the isolated policy and repository staged. Keep both
repositories and their credentials for recovery. The shared copy ages
after cutover. Check its recovery point before restoring from it.

## Maintenance slots

Pass space-separated namespace/app pairs for subsequent small batches.
The inventory includes inactive Git configurations. Append new apps using
a free slot from 0 to 79 and keep existing slot numbers stable. Full
maintenance starts daily at 18-minute intervals. Quick maintenance starts
four times daily, about two hours after the corresponding full start and
every six hours thereafter. UTC avoids DST shifts. These slots separate
scheduled starts only. Slow jobs, controller retries, and legacy shared
maintenance can overlap. Check job duration and TrueNAS load before
expanding a batch.
