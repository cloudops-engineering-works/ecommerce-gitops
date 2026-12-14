{{- define "frontend.labels" -}}
app.kubernetes.io/name: ecommerce-frontend
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: frontend
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}
