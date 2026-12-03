{{/*
Проверки, которые обязаны РОНЯТЬ установку, а не предупреждать.

Каждая из них закрывает случай, где неверная установка выглядит рабочей:
пустой образ даёт ImagePullBackOff, отсутствующий Secret — CreateContainerConfigError,
пустой адрес Vault — сервер, который стартует и отказывает на первой заявке.
Ошибка на `helm install` дешевле любого из этих трёх.
*/}}
{{- define "alatyr.validate" -}}
{{- if not .Values.image.server }}
{{- fail "image.server не задан: например s3m4rgl/alatyr-server или копия образа в вашем реестре" }}
{{- end }}
{{- if not .Values.image.frontend }}
{{- fail "image.frontend не задан" }}
{{- end }}
{{- if not .Values.image.tag }}
{{- fail "image.tag не задан: `latest` в проде означает «неизвестно, что развёрнуто»" }}
{{- end }}
{{- if not .Values.secrets.existingSecret }}
{{- fail "secrets.existingSecret не задан: значений секретов в values нет намеренно — они уезжают в git и в `helm get values`" }}
{{- end }}
{{- if not .Values.vault.addr }}
{{- fail "vault.addr не задан: чарт ожидает ГОТОВЫЙ Vault и не поднимает УЦ внутри себя (если УЦ ещё нет — набор развёртывания из выпуска)" }}
{{- end }}
{{- if not (has .Values.vault.auth (list "approle" "token")) }}
{{- fail "vault.auth должен быть approle или token" }}
{{- end }}
{{- if not (has .Values.postgres.mode (list "external" "embedded")) }}
{{- fail "postgres.mode должен быть external или embedded" }}
{{- end }}
{{- if and (gt (int .Values.server.replicas) 1) (not .Values.server.acknowledgeMultiReplicaLimits) }}
{{- fail "server.replicas > 1: поллинг SCEP рассчитан на ОДНУ реплику, а ограничение частоты не общее между репликами. Если это осознанное решение — server.acknowledgeMultiReplicaLimits: true" }}
{{- end }}
{{- if and .Values.vault.caCertPath (hasPrefix "/etc/alatyr/trust/" .Values.vault.caCertPath) (not .Values.trust.existingConfigMap) }}
{{- fail "vault.caCertPath указывает в /etc/alatyr/trust, а trust.existingConfigMap не задан — файла в поде не будет" }}
{{- end }}
{{- if .Values.adcsRevoke.enabled }}
{{- if not (hasPrefix "https://" .Values.adcsRevoke.winrmUrl) }}
{{- fail "adcsRevoke.enabled: adcsRevoke.winrmUrl обязателен и только https:// — учётка и команда отзыва иначе шли бы по сети открыто" }}
{{- end }}
{{- if not .Values.adcsRevoke.caConfig }}
{{- fail "adcsRevoke.enabled: adcsRevoke.caConfig обязателен (строка УЦ, как в certutil -config)" }}
{{- end }}
{{- if not .Values.adcsRevoke.user }}
{{- fail "adcsRevoke.enabled: adcsRevoke.user обязателен" }}
{{- end }}
{{- if not .Values.adcsRevoke.passwordSecretKey }}
{{- fail "adcsRevoke.enabled: adcsRevoke.passwordSecretKey обязателен — ключ пароля учётки в secrets.existingSecret" }}
{{- end }}
{{- if and (not .Values.adcsRevoke.caCertPath) (not .Values.adcsRevoke.tlsSpkiSha256) }}
{{- fail "adcsRevoke.enabled: нужен adcsRevoke.caCertPath или adcsRevoke.tlsSpkiSha256 (лучше оба) — системным корням хост УЦ не доверяется" }}
{{- end }}
{{- if and .Values.adcsRevoke.caCertPath (hasPrefix "/etc/alatyr/trust/" .Values.adcsRevoke.caCertPath) (not .Values.trust.existingConfigMap) }}
{{- fail "adcsRevoke.caCertPath указывает в /etc/alatyr/trust, а trust.existingConfigMap не задан — файла в поде не будет" }}
{{- end }}
{{- end }}
{{- if and .Values.server.agentPackages.enabled .Values.server.agentPackages.persistentVolumeClaim.enabled (not .Values.server.agentPackages.persistentVolumeClaim.claimName) }}
{{- fail "server.agentPackages.persistentVolumeClaim.enabled, а persistentVolumeClaim.claimName не задан: имя PVC обязательно (несколько реплик иначе пишут на разные emptyDir, и пакеты пропадут)" }}
{{- end }}
{{- if .Values.server.agentPackages.enabled }}
{{- if not (has .Values.server.agentPackages.storage (list "pvc" "emptyDir")) }}
{{- fail (printf "server.agentPackages.storage=%v: допустимо pvc или emptyDir" .Values.server.agentPackages.storage) }}
{{- end }}
{{- $vol := include "alatyr.agentPackagesVolume" . }}
{{- if and (gt (int .Values.server.replicas) 1) (ne $vol "existing-pvc") }}
{{- fail "server.replicas > 1 с пакетами агента: нужен готовый общий том ReadWriteMany — server.agentPackages.persistentVolumeClaim.enabled=true и claimName (PVC чарта — ReadWriteOnce, emptyDir у каждой реплики свой: пакеты разойдутся)" }}
{{- end }}
{{- if and (eq $vol "emptydir") (le (int .Values.server.agentPackages.storeMaxMB) 0) }}
{{- fail "server.agentPackages.storage=emptyDir без storeMaxMB: свободное место в emptyDir считается по диску узла, а не по sizeLimit, и переполнение выселит под. Задайте storeMaxMB меньше sizeLimit" }}
{{- end }}
{{- end }}
{{- if and (eq .Values.postgres.mode "embedded") (not .Values.postgres.backup.enabled) }}
{{- fail "postgres.mode=embedded без postgres.backup.enabled: один под без резервной копии — это отложенная потеря данных. Включите копию либо возьмите внешнюю базу" }}
{{- end }}
{{- if and .Release.IsUpgrade (eq (include "alatyr.imageLine" .) "old") }}
{{- fail (printf "image.tag=%s ниже %s, а чарт — %s: его хук upgrade-check исполняется из образа сервера, и в образе ниже %s такой команды нет. Обновляйте образ вместе с чартом (image.tag не ниже %s.0) либо берите чарт своей версии" (toString .Values.image.tag) (include "alatyr.upgradeGateLine" .) (include "alatyr.upgradeGateLine" .) (include "alatyr.upgradeGateLine" .) (include "alatyr.upgradeGateLine" .)) }}
{{- end }}
{{- end -}}
