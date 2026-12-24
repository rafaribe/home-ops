# Talos with TOPF

Use TOPF 0.7.0, Task, SOPS with the cluster age identity, and a talosctl
version matching the target Talos release. Run these commands from `talos/`.

```sh
task validate
task diff
task diff NODE=tpi-2
```

Validation renders every inventory entry offline in a private temporary directory,
runs Talos metal validation, then removes the files. Diff contacts the live nodes.
It skips the reserved srv-01 entry by default. Exit code 2 from TOPF means changes
were detected. The task accepts that result and propagates errors.

After reviewing the diff, use `task apply NODE=tpi-2` for one machine or
`task upgrade NODE=tpi-2` for a Talos image change. Both ask for confirmation.
Check node health, storage and disruption budgets before each operation.
A node upgrade can reboot and uncordon the machine. Keep maintenance nodes out
of the rollout. For a fresh install use the TOPF maintenance-mode workflow
and verify the disk selector against the physical device first.

## Inventory and secrets

- `topf.yaml` defines hosts, MACs, disk selectors, versions and Image Factory
  schematics. `all/` is shared, `control-plane/` contains API, VIP and etcd
  settings, and `class/` separates x86 workers from RK1 workers. RK1 installs to eMMC.
- `talsecret.sops.yaml` remains the original SOPS-encrypted cluster bundle.
  TOPF reads it via `secretsPath`. Never regenerate it for this cluster.
  The previous encrypted `talenv.sops.yaml` is retained for recovery only.
  Public network values are in the inventory and patches.
- Raw `topf render` output and client credentials contain plaintext secrets.
  Keep them out of Git. To create a short-lived client config in a fresh shell,
  use `umask 077`, then `topf talosconfig --validity 1h > talosconfig` and
  `export TALOSCONFIG="$PWD/talosconfig"`. Remove the file after use.
- Run `topf schematic-ids` after editing a schematic. Register changed schematics
  with `topf schematic-ids --submit-to-factory` before using new images.

## Version changes

TOPF uses the running version during online operations and the target version
for offline renders. The network and Kubernetes templates support the 1.13 to
1.14 transition. The etcd template switches to EtcdMemberConfig on 1.15.
Keep PodSecurity admission enabled to match the running control planes.
Keep the legacy kubelet section while the two host-path mounts are required.

Upgrade one minor at a time. Review the [support matrix](https://docs.siderolabs.com/talos/v1.15/getting-started/support-matrix)
and take an encrypted etcd snapshot first. For Kubernetes, use
`talosctl -n 10.0.1.2 upgrade-k8s --to VERSION --dry-run` and inspect the plan
before running it without the dry-run flag. Update kubernetesVersion after
each successful step. Validate and diff again before applying any changes.
