{{- define "chart.fullname" -}}
{{- .Release.Name -}}
{{- end -}}

{{- define "chart.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end -}}

{{- define "chart.selectorLabels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Допустимые Origin админки: явный server.corsOrigins плюс адрес, который
чарт знает сам, — ingress.host (https, если у ingress есть TLS или
выпускающий УЦ). Без ingress задайте corsOrigins: иначе сервер отвергнет
вход в админку по Origin. Повторы убираются; пустые элементы списка — тоже.
*/}}
{{- define "alatyr.corsOrigins" -}}
{{- $o := list -}}
{{- range (splitList "," (.Values.server.corsOrigins | default "")) -}}
{{- $t := trim . -}}
{{- if $t -}}{{- $o = append $o $t -}}{{- end -}}
{{- end -}}
{{- if and .Values.ingress.enabled .Values.ingress.host -}}
{{- $scheme := "http" -}}
{{- if or .Values.ingress.tlsSecretName .Values.ingress.clusterIssuer -}}{{- $scheme = "https" -}}{{- end -}}
{{- $o = append $o (printf "%s://%s" $scheme .Values.ingress.host) -}}
{{- end -}}
{{- join "," (uniq $o) -}}
{{- end -}}

{{/*
Проверка перед обновлением на 1.7 — хук pre-upgrade
templates/upgrade-check-job.yaml.

alatyr.upgradeGateLine — линия, которую чарт пишет аннотацией на Deployment
сервера: «этот релиз уже ставился чартом с проверкой». Аналог метки
.env.installed-1.7 набора развёртывания.

alatyr.installedLine — значение этой аннотации у РАБОТАЮЩЕГО Deployment
(lookup, до замены). Пусто — релиз ставился чартом 1.6.x или lookup ответа
не дал (helm template, --dry-run): тогда проверка полная.
*/}}
{{- define "alatyr.upgradeGateLine" -}}1.7{{- end -}}

{{/*
alatyr.imageLine — сравнение image.tag с линией проверки: "new" — ядро тега
X.Y.Z не ниже 1.7 (аннотацию линии ставить можно: сервер этого релиза — код
1.7); "old" — ядро ниже 1.7; "unknown" — тег не версия (sha, latest):
аннотацию не ставим, проверка остаётся полной.

Сравнивается только ядро X.Y.Z, а не тег целиком: теги вида 1.7.0.5 или
1.7.0_x — не semver, и semverCompare на них роняет отрисовку, а помощник
вызывается безусловно (аннотация сервера) — упал бы и helm install.
*/}}
{{- define "alatyr.imageLine" -}}
{{- $t := trimPrefix "v" (toString .Values.image.tag) -}}
{{- $core := regexFind "^[0-9]+\\.[0-9]+\\.[0-9]+" $t -}}
{{- if $core -}}
{{- if semverCompare (printf ">=%s.0" (include "alatyr.upgradeGateLine" .)) $core -}}new{{- else -}}old{{- end -}}
{{- else -}}unknown{{- end -}}
{{- end -}}

{{- define "alatyr.installedLine" -}}
{{- $d := lookup "apps/v1" "Deployment" .Values.namespace (printf "%s-server" (include "chart.fullname" .)) -}}
{{- if $d -}}
{{- index (($d.metadata).annotations | default dict) "alatyr/upgrade-gate" | default "" -}}
{{- end -}}
{{- end -}}

{{/*
Том пакетов агента: off | existing-pvc | chart-pvc | emptydir.
*/}}
{{- define "alatyr.agentPackagesVolume" -}}
{{- $p := .Values.server.agentPackages -}}
{{- if not $p.enabled -}}off
{{- else if $p.persistentVolumeClaim.enabled -}}existing-pvc
{{- else if eq $p.storage "pvc" -}}chart-pvc
{{- else -}}emptydir
{{- end -}}
{{- end -}}
