machine:
  kubelet:
    image: ghcr.io/siderolabs/kubelet:{{ .KubernetesVersion }}
    defaultRuntimeSeccompProfileEnabled: true
    disableManifestsDirectory: true
    extraConfig:
      maxPods: 300
      serializeImagePulls: false
      featureGates:
        ImageVolume: true
        ResourceHealthStatus: true
      systemReserved:
        cpu: "500m"
        memory: "1536Mi"
        ephemeral-storage: "2Gi"
      kubeReserved:
        cpu: "500m"
        memory: "1536Mi"
        ephemeral-storage: "2Gi"
    extraArgs:
      rotate-server-certificates: true
    nodeIP:
      validSubnets:
        - 10.0.0.0/22
---
# Preserve machine.kubelet.extraMounts and the original node labels and taints.
apiVersion: v1alpha1
kind: KubeletConfig
$patch: delete
---
apiVersion: v1alpha1
kind: KubeNodeConfig
$patch: delete
