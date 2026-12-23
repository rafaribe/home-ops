<div align="center">

<img src="docs/src/images/logo.png" align="center" width="144px" height="144px"/>

### My home operations repository :octocat:

_... managed with Flux, Renovate and GitHub Actions_ :robot:

</div>

<div align="center">

[![Discord](https://img.shields.io/discord/673534664354430999?style=for-the-badge&label&logo=discord&logoColor=white&color=blue)](https://discord.gg/home-operations)&nbsp;&nbsp;
[![Talos](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Ftalos_version.json&style=for-the-badge&logo=talos&logoColor=white&color=blue&label=%20)](https://talos.dev)&nbsp;&nbsp;
[![Kubernetes](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fkubernetes_version.json&style=for-the-badge&logo=kubernetes&logoColor=white&color=blue&label=%20)](https://kubernetes.io)&nbsp;&nbsp;
[![Renovate](https://img.shields.io/github/actions/workflow/status/rafaribe/home-ops/renovate.yaml?branch=main&label=&logo=renovatebot&style=for-the-badge&color=blue)](https://github.com/rafaribe/home-ops/actions/workflows/renovate.yaml)

</div>

<div align="center">

[![Age-Days](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_age_days.json&style=flat-square&label=Age)](https://github.com/kashalls/kromgo)&nbsp;&nbsp;
[![Uptime-Days](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_uptime_days.json&style=flat-square&label=Uptime)](https://github.com/kashalls/kromgo)&nbsp;&nbsp;
[![Node-Count](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_node_count.json&style=flat-square&label=Nodes)](https://github.com/kashalls/kromgo)&nbsp;&nbsp;
[![Pod-Count](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_pod_count.json&style=flat-square&label=Pods)](https://github.com/kashalls/kromgo)&nbsp;&nbsp;
[![CPU-Usage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_cpu_usage.json&style=flat-square&label=CPU)](https://github.com/kashalls/kromgo)&nbsp;&nbsp;
[![Memory-Usage](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Frafaribe%2Fhome-ops%2Fbadges%2Fcluster_memory_usage.json&style=flat-square&label=Memory)](https://github.com/kashalls/kromgo)

</div>

---

## :book:&nbsp; Overview

This repository holds the code for my home infrastructure: a mixed amd64/arm64 Kubernetes cluster running on [Talos Linux](https://www.talos.dev). Everything in the cluster is declared here and reconciled by [Flux](https://fluxcd.io). [Renovate](https://docs.renovatebot.com) watches the repository and opens PRs for new releases, and minor updates from trusted sources merge automatically.

---

## :sailboat:&nbsp; Kubernetes

### Bootstrap

1. **Talos:** [talhelper](https://github.com/budimanjojo/talhelper) renders machine configs from [`talos/talconfig.yaml`](talos/talconfig.yaml), with secrets in SOPS-encrypted `talenv` and `talsecret` files. `talosctl` applies them to each node.
2. **Integrations:** [`talos/integrations/helmfile.fish`](talos/integrations/helmfile.fish) uses [Helmfile](https://github.com/helmfile/helmfile) to install the CRDs and the minimum needed to get the cluster on its feet: Cilium, CoreDNS, kubelet-csr-approver, Spegel and the Flux Operator.
3. **Flux:** the `flux-instance` points Flux at this repository, and from then on Flux manages everything, including the components installed in step 2.

### GitOps

Flux watches [`kubernetes/flux/cluster`](kubernetes/flux/cluster), which recursively applies every app under [`kubernetes/apps`](kubernetes/apps). Each app has a `ks.yaml` (a Flux `Kustomization`) and an `app/` folder, which usually holds a `HelmRelease` built on the [bjw-s app-template](https://github.com/bjw-s-labs/helm-charts) chart. Shared building blocks live in [`kubernetes/components`](kubernetes/components): VolSync and Kopiur backups, Dragonfly, Kanidm OIDC clients, alerts and namespace defaults.

```text
📁 kubernetes
├── 📁 apps         # applications, grouped by namespace
├── 📁 components   # reusable kustomize components
└── 📁 flux         # flux entry point
📁 talos            # talhelper config, patches and bootstrap helmfiles
📁 terraform        # cloudflare, authentik, servarr, proxmox and talos
📁 .taskfiles       # task runner recipes (flux, rook, volsync, ...)
```

### Core components

| Area | Components |
|---|---|
| :globe_with_meridians: Networking | [Cilium](https://cilium.io) (eBPF CNI and LoadBalancer), [Envoy Gateway](https://gateway.envoyproxy.io) (Gateway API), [external-dns](https://github.com/kubernetes-sigs/external-dns) for Pi-hole, [cert-manager](https://cert-manager.io) with Cloudflare DNS-01 |
| :floppy_disk: Storage | [Rook-Ceph](https://rook.io) (block, file and object), [OpenEBS](https://openebs.io) local hostpath, [democratic-csi](https://github.com/democratic-csi/democratic-csi), [csi-driver-nfs](https://github.com/kubernetes-csi/csi-driver-nfs), [Garage](https://garagehq.deuxfleurs.fr) (S3) |
| :recycle: Backup | [VolSync](https://github.com/backube/volsync) and [Kopiur](kubernetes/apps/kopiur-system/kopiur) with [Kopia](https://kopia.io) repositories |
| :closed_lock_with_key: Secrets and auth | [External Secrets](https://external-secrets.io) backed by [Akeyless](https://www.akeyless.io), [SOPS](https://github.com/getsops/sops) for bootstrap secrets, [Kanidm](https://kanidm.com) for SSO, managed by [kaniop](https://github.com/pando85/kaniop) |
| :elephant: Databases | [CloudNative-PG](https://cloudnative-pg.io), [Dragonfly](https://www.dragonflydb.io) |
| :chart_with_upwards_trend: Observability | [kube-prometheus-stack](https://github.com/prometheus-community/helm-charts), [Grafana](https://grafana.com), [VictoriaLogs](https://docs.victoriametrics.com/victorialogs/) with [Fluent Bit](https://fluentbit.io), [Gatus](https://gatus.io), [Kromgo](https://github.com/kashalls/kromgo), [UnPoller](https://unpoller.com) |
| :gear: Cluster ops | [Spegel](https://github.com/spegel-org/spegel), [Reloader](https://github.com/stakater/Reloader), [Descheduler](https://github.com/kubernetes-sigs/descheduler), [KEDA](https://keda.sh), [VPA](https://github.com/kubernetes/autoscaler/tree/master/vertical-pod-autoscaler) and [Goldilocks](https://github.com/FairwindsOps/goldilocks), [Actions Runner Controller](https://github.com/actions/actions-runner-controller) |
| :zap: Hardware | Intel GPU device plugin and DRA driver, NVIDIA device plugin, generic-device-plugin (Rockchip NPU, TUN), Node Feature Discovery |

### Apps

<details>
<summary>Click to see what's running, by namespace</summary>

| Namespace | Apps |
|---|---|
| `ai` | lattice, mcp-servers, ollama, open-webui, toolhive |
| `database` | chartdb, cloudnative-pg, databasus, dragonfly, pgadmin, portabase, whodb |
| `downloads` | aurral, bazarr, explo, lidarr, omegabrr, prowlarr, qbittorrent, radarr, readarr, recyclarr, sabnzbd, slskd, sonarr, soularr |
| `games` | fgc, romm |
| `home` | go2rtc, home-assistant, immich, mosquitto, sparkyfitness, zigbee2mqtt |
| `media` | audiobookshelf, bookboss, jellyfin, jellyseerr, komga, maintainerr, media-browser, musicgrabber, navidrome, plex, soulsync, stash, tautulli, wizarr, your-spotify |
| `services` | actual, affine, airtrail, atuin, cyberchef, docmost, filex, glance, homebox, homelable, homepage, ignis, it-tools, karakeep, kitchenowl, leafwiki, linkding, littlelink, lubelog, mealie, miniflux, n8n, nutritrace, obsidian-couchdb, omni-tools, paperless, picoshare, radicale, safebucket, slink, smtp-relay, stirling-pdf, syncstorage-rs, tandoor, thelounge, trek |
| `storage` | democratic-csi, garage, kopia, openebs, syncthing, volsync |
| `system-controllers` | fstrim, homelab-assistant, nvidia, reaplet, reloader, talos-etcd-defrag |

</details>

---

## :computer:&nbsp; Hardware

| Node | Role | CPU | RAM | Arch | Notes |
|---|---|---|---|---|---|
| `srv-02`, `srv-03`, `srv-07` | control plane | 4 cores | 16 GB | amd64 | Ceph OSDs, Intel iGPU |
| `srv-04` | worker | 8 cores | 32 GB | amd64 | Ceph OSD, Intel iGPU, NVIDIA GPU |
| `srv-05`, `srv-06` | worker | 4 cores | 16 GB | amd64 | Ceph OSDs, Intel iGPU |
| `srv-08` | worker | 16 cores | 32 GB | amd64 | Ceph OSD, AMD GPU |
| `tpi-1` … `tpi-4` | worker | 8 cores | 16–32 GB | arm64 | [Turing Pi 2](https://turingpi.com) with RK1 modules, Rockchip NPU on `tpi-1` |

The Ceph cluster has about 6 TB of raw capacity. Bulk media sits on a [TrueNAS SCALE](https://www.truenas.com/truenas-scale/) box outside the cluster, mounted over NFS.

---

## :cloud:&nbsp; External services

| Service | Purpose |
|---|---|
| [Cloudflare](https://www.cloudflare.com) | Public DNS and DNS-01 challenges for certificates |
| [Akeyless](https://www.akeyless.io) | Secret storage behind External Secrets |
| [GitHub](https://github.com) | Repository hosting, Renovate and Actions (self-hosted runners) |
| [TrueNAS SCALE](https://www.truenas.com/truenas-scale/) | NAS for bulk storage and Kopia repositories |

---

## :wrench:&nbsp; Tooling

| Tool | Purpose |
|---|---|
| [task](https://taskfile.dev) | Day-to-day recipes in [`Taskfile.yml`](Taskfile.yml) and [`.taskfiles`](.taskfiles) |
| [talhelper](https://github.com/budimanjojo/talhelper) / `talosctl` | Generate and apply Talos configs |
| [sops](https://github.com/getsops/sops) + [age](https://github.com/FiloSottile/age) | Encrypt the secrets that have to live in git |
| [pre-commit](https://pre-commit.com) | Keep YAML and shell scripts consistent |
| [flux-local](https://github.com/allenporter/flux-local) | Test and diff Flux manifests locally |
| [kubesearch](https://kubesearch.dev) | See how others in the community deploy the same apps |

---

## :handshake:&nbsp; Thanks

A lot of inspiration for this cluster came from people who share their setups in the [Home Operations](https://discord.gg/home-operations) community:

[onedr0p/home-ops](https://github.com/onedr0p/home-ops) ·
[bjw-s/home-ops](https://github.com/bjw-s-labs/home-ops) ·
[xUnholy/k8s-gitops](https://github.com/xUnholy/k8s-gitops) ·
[billimek/k8s-gitops](https://github.com/billimek/k8s-gitops) ·
[carpenike/k8s-gitops](https://github.com/carpenike/k8s-gitops) ·
[rust84/k8s-gitops](https://github.com/rust84/k8s-gitops) ·
[blackjid/homelab-gitops](https://github.com/blackjid/homelab-gitops) ·
[toboshii/k8s-gitops](https://github.com/toboshii/k8s-gitops) ·
[Truxnell/home-cluster](https://github.com/Truxnell/home-cluster) ·
[haraldkoch/kochhaus-home](https://github.com/haraldkoch/kochhaus-home) ·
[auricom/home-ops](https://github.com/auricom/home-ops)

---

## :star:&nbsp; Star history

[![Star History Chart](https://api.star-history.com/svg?repos=rafaribe/home-ops&type=Date)](https://star-history.com/#rafaribe/home-ops&Date)
