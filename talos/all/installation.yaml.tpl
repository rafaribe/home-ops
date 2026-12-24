# Keep existing disk selectors, including WWIDs and the RK1 eMMC target.
machine:
  install:
    image: factory.talos.dev/metal-installer/{{ .Node.ResolvedSchematicID }}:{{ .TalosVersion }}
    wipe: false
    grubUseUKICmdline: true
{{- with index .Node.Data "diskSelector" }}
    diskSelector:{{ . | toYAML | nindent 6 }}
{{- end }}
---
apiVersion: v1alpha1
kind: UnattendedInstallConfig
$patch: delete
