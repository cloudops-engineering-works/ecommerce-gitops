{{- define "backend.labels" -}}
app.kubernetes.io/name: ecommerce-backend
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "backend.image" -}}
{{ .Values.image.repository }}:{{ required "image.tag is required" .Values.image.tag }}
{{- end }}

{{- define "backend.env" -}}
envFrom:
  - configMapRef:
      name: {{ .Release.Name }}-config
  - secretRef:
      name: {{ .Values.existingSecret }}
{{- end }}

{{- define "backend.volumeMounts" -}}
volumeMounts:
  - name: database-ca
    mountPath: /etc/postgresql/tls
    readOnly: true
{{- end }}

{{- define "backend.volumes" -}}
volumes:
  - name: database-ca
    secret:
      secretName: {{ .Values.databaseCASecret }}
      items:
        - key: ca.crt
          path: ca.crt
{{- end }}
