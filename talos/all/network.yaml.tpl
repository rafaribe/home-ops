machine:
  certSANs: [10.0.1.20, main.home.arpa, 127.0.0.1, "*.home.arpa"]
---
apiVersion: v1alpha1
kind: HostnameConfig
auto: "off"
hostname: {{ .Node.Host }}
---
apiVersion: v1alpha1
kind: LinkAliasConfig
name: ethSel0
selector:
  match: glob("{{ .Node.Data.mac }}", mac(link.hardware_addr))
---
apiVersion: v1alpha1
kind: DHCPv4Config
name: ethSel0
---
apiVersion: v1alpha1
kind: LinkConfig
name: ethSel0
mtu: 1500
routes:
  - gateway: 10.0.0.1
---
{{ if semverCompare ">= 1.14.0-0" (.Node.RuntimeData.TalosVersion | default .TalosVersion) -}}
apiVersion: v1alpha1
kind: KubeNetworkConfig
podSubnets: [10.42.0.0/16]
serviceSubnets: [10.43.0.0/16]
---
apiVersion: v1alpha1
kind: KubeFlannelCNIConfig
$patch: delete
# Talos 1.14 DiscoveryServiceConfig
# Replaces deprecated v1alpha1 cluster.discovery.registries
---
apiVersion: v1alpha1
kind: DiscoveryServiceConfig
name: default
endpoint: https://discovery.talos.dev/
# Talos 1.14 ResolverConfig
# Replaces deprecated v1alpha1 machine.features.hostDNS
---
apiVersion: v1alpha1
kind: ResolverConfig
hostDNS:
  enabled: true
  resolveMemberNames: true
  forwardKubeDNSToHost: false
nameservers:
  - address: 10.0.0.254
  - address: 1.1.1.1
searchDomains:
  disableDefault: false
{{ else -}}
machine:
  features:
    hostDNS:
      enabled: true
      forwardKubeDNSToHost: false
      resolveMemberNames: true
cluster:
  discovery:
    registries:
      service:
        disabled: false
  network:
    cni:
      name: none
    podSubnets: [10.42.0.0/16]
    serviceSubnets: [10.43.0.0/16]
---
apiVersion: v1alpha1
kind: ResolverConfig
nameservers:
  - address: 10.0.0.254
  - address: 1.1.1.1
searchDomains:
  disableDefault: false
{{ end }}
