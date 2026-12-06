{{/*
=============================================================================
Közös építőelemek. A konvenciók (amit a chart nem enged paraméterezni) itt
vannak egy helyen.
=============================================================================
*/}}

{{/* A cluster, amelybe az Application-ök telepítenek (az Argo CD saját clustere) */}}
{{- define "aks-baseline.destinationServer" -}}
https://kubernetes.default.svc
{{- end }}

{{/* Projektnevek */}}
{{- define "aks-baseline.project.platform" -}}platform{{- end }}
{{- define "aks-baseline.project.product" -}}product{{- end }}

{{/*
A platformkomponensek namespace-ei (konvenció). A platform projekt ezekbe
telepíthet, a product projekt ezekbe nem.
*/}}
{{- define "aks-baseline.platformNamespaces" -}}
- {{ .Release.Namespace }}
- kube-system
- ingress-controller
- external-dns
- cert-manager
{{- end }}

{{/* Közös címkék minden objektumon */}}
{{- define "aks-baseline.labels" -}}
app.kubernetes.io/part-of: aks-baseline
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end }}

{{/*
Egységes szinkronizálási szabály minden Application-ön:
 - AutoSync a values autoSync blokkja szerint,
 - a megadott syncOptions (a platform-namespace-eket az Argo CD hozza létre),
 - újrapróbálás: az egymásra épülő komponensek (CRD-re, webhookra várók)
   maguktól beállnak.
Hívás: include "aks-baseline.syncPolicy" (list $ (list "Opt=true" ...))
*/}}
{{- define "aks-baseline.syncPolicy" -}}
{{- $root := index . 0 -}}
{{- $options := index . 1 -}}
syncPolicy:
  automated:
    {{- toYaml $root.Values.autoSync | nindent 4 }}
  {{- with $options }}
  syncOptions:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  retry:
    limit: 10
    backoff:
      duration: 15s
      factor: 2
      maxDuration: 5m
{{- end }}

{{/*
Az Application fejléce: név, namespace (az Argo CD-é), finalizer (törléskor
az Argo CD a létrehozott erőforrásokat is törli), szinkronizálási hullám.
Hívás: include "aks-baseline.applicationMetadata" (list $ "név" "hullám")
*/}}
{{- define "aks-baseline.applicationMetadata" -}}
{{- $root := index . 0 -}}
metadata:
  name: {{ index . 1 }}
  namespace: {{ $root.Release.Namespace }}
  labels:
    {{- include "aks-baseline.labels" $root | nindent 4 }}
  annotations:
    argocd.argoproj.io/sync-wave: {{ index . 2 | quote }}
  finalizers:
    - resources-finalizer.argocd.argoproj.io
{{- end }}

{{/* A Let's Encrypt ACME-végpontja a választott környezet szerint */}}
{{- define "aks-baseline.acmeServer" -}}
{{- if eq .Values.apps.certManager.letsencryptEnvironment "production" -}}
https://acme-v02.api.letsencrypt.org/directory
{{- else -}}
https://acme-staging-v02.api.letsencrypt.org/directory
{{- end }}
{{- end }}
