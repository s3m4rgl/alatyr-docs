# REST API

Эта страница — перечень HTTP-эндпоинтов сервера Alatyr 1.7.0: метод, путь
и одна строка назначения. Кто к чему допущен и как устроены ключевые потоки
(одобрение, отклонение, отзыв, сервисные аккаунты, сети) — в
[Управлении и ролях](administration.md); реестр SSH-ключей и Keyholder API —
в [Реестре ключей](ssh/registry.md). Полное описание тел запросов и ответов
отдаёт сам сервер по адресу `/swagger/`.

Базовый префикс — `/api/v1`. Вне его живут три служебных пути: `GET /health`,
`GET /metrics` и интерактивная спецификация `GET /swagger/`.

Формат ответа — JSON, кроме четырёх мест:

| Путь | Что отдаёт |
|---|---|
| `GET /api/v1/ssh/krl` | двоичный файл OpenSSH KRL |
| `GET /api/v1/keyholder/krl` | то же, для целевого сервера |
| `GET /api/v1/certificates/{serial}/bundle` | ZIP |
| `GET /metrics` | текстовая экспозиция Prometheus |

## Аутентификация

Большинство эндпоинтов требуют `Authorization: Bearer <token>` — либо JWT
(Keycloak или локальная аутентификация), либо токен сервисного аккаунта
(`wca_*`). Ролевая модель (`cert-admin`/`cert-approver`/`cert-viewer`/
`cert-auto-approver`) описана в [Администрирование](administration.md),
раздел «Роли».

Отдельная, не-Bearer схема авторизации — у эндпоинтов, которыми пользуется
агент, а не человек или UI:

- `POST /api/v1/enroll` и остальные `/enroll/*` — сессии администратора не
  требуют, но подчиняются собственным проверкам: одноразовый nonce,
  `enrollment_token` устройства, подпись источника заявки, ограничение
  частоты.
- `GET /api/v1/requests/{id}/status`, `/bundle-version`, `/certificate`,
  `/agent-update` и `POST /api/v1/requests/{id}/checkin`, `/logs` — заголовок
  `X-Agent-Secret`, выданный при регистрации.
- `/api/v1/keyholder/*` — разрешённые сети (CIDR), ограничение частоты и
  токен сервера. Разбор — в [Реестре ключей](ssh/registry.md).
- `POST /api/v1/k8s/credential` — взаимный TLS на отдельном слушателе, см.
  раздел «Выдача credential для Kubernetes» ниже.

## Аутентификация и сессия (`auth`)

| Метод и путь | Назначение |
|---|---|
| `POST /api/v1/auth/callback` | Обмен PKCE authorization code на access/refresh токены (Keycloak) |
| `POST /api/v1/auth/refresh` | Обновление access-токена по refresh-токену |
| `POST /api/v1/auth/logout` | Выход (инвалидация сессии) |
| `GET /api/v1/auth/me` | Текущий пользователь (email, роль) |
| `GET /api/v1/auth/config` | Публичная конфигурация аутентификации |
| `POST /api/v1/auth/local/login` | Локальный логин по email+паролю |
| `POST /api/v1/auth/change-password` | Смена собственного пароля (локальная аутентификация) |

## Регистрация и агент (`agent`)

Эти маршруты вызывает агент; администратору они нужны только для понимания
журналов.

| Метод и путь | Назначение |
|---|---|
| `POST /api/v1/enroll` | Регистрация устройства и отправка CSR (машинная цель `wifi`) |
| `POST /api/v1/enroll/nonce` | Выдача одноразового nonce (и, для первой регистрации с TPM, challenge Credential Activation) |
| `POST /api/v1/enroll/source-nonce` | Выдача nonce для подписи источника заявки |
| `POST /api/v1/enroll/user` | Пользовательская заявка для уже зарегистрированного устройства (`user_mtls`, `ad_logon`, `k8s`, `vpn`) |
| `POST /api/v1/enroll/user-token` | Выдача пользовательского токена устройства службе агента |
| `POST /api/v1/enroll/ssh` | Заявка на SSH-сертификат для уже зарегистрированного устройства |
| `POST /api/v1/enroll/ssh-key` | Регистрация SSH-ключа из аппаратного хранилища |
| `POST /api/v1/enroll/ssh-key/status` | Текущий статус SSH-ключей этого устройства (агент показывает его в своём окне) |
| `POST /api/v1/enroll/token-recover` | Восстановление `enrollment_token` устройства по доказательству владения закреплённым аппаратным ключом |
| `POST /api/v1/enroll/custody-nonce` | Одноразовый nonce для заявления о ключе хранения устройства |
| `POST /api/v1/enroll/custody-key` | Закрепление ключа хранения устройства (ключ в TPM этой машины) |
| `POST /api/v1/enroll/key-handover-nonce` | Одноразовый nonce для передачи закреплённого ключа при смене пользователя |
| `POST /api/v1/enroll/key-spki-status` | Есть ли у устройства действующий сертификат или заявка на ключе — агент спрашивает перед удалением ключа |
| `POST /api/v1/enroll/ak-rotation/challenge` | Начало смены ключа аттестации TPM (AK): challenge для нового AK |
| `POST /api/v1/enroll/ak-rotation/commit` | Завершение смены AK: доказательство нового ключа и его закрепление |
| `POST /api/v1/enroll/app-attest/challenge` | Challenge для Apple App Attest |
| `POST /api/v1/enroll/app-attest` | Приём аттестации Apple App Attest |
| `POST /api/v1/enroll/app-attest/capability` | Агент macOS сообщает, доступен ли App Attest на этой машине |
| `GET /api/v1/enroll/test-vm-policy` | Разрешены ли тестовые виртуальные машины macOS |
| `POST /api/v1/enroll/scep-challenge` | Пароль-вызов SCEP для заявки `ad_logon` |
| `POST /api/v1/enroll/identity-sid` | Поиск SID пользователя по UPN в каталоге для заявки `ad_logon`; существует, только когда каталог настроен, см. [Откуда берутся UPN и SID](ad-logon/identity.md#откуда-sid) |
| `POST /api/v1/enroll/purposes` | Какие цели назначены этому устройству |
| `POST /api/v1/enroll/purpose-request` | Запрос цели с самого устройства (сотрудник просит, администратор решает) |
| `POST /api/v1/enroll/crl` | Списки отзыва для клиента вне домена, см. [Вход по RDP](ad-logon/rdp.md#клиент-вне-домена-списки-отзыва-контроллера) |
| `POST /api/v1/enroll/issuance-directives/{id}/report` | Отчёт устройства об исходе адресного предписания на выдачу |
| `POST /api/v1/requests/self-reissue` | Перевыпуск сертификата цели на новом ключе по просьбе устройства; всегда ждёт одобрения человеком |
| `GET /api/v1/requests/{id}/status` | Статус заявки на выпуск |
| `POST /api/v1/requests/{id}/checkin` | Связь агента с сервером: подтверждение установки сертификата и получение заданий |
| `POST /api/v1/requests/{id}/logs` | Загрузка снимка журнала агента по запросу администратора |
| `GET /api/v1/requests/{id}/bundle-version` | Короткая проверка версии набора сертификатов; полный `.../certificate` агент запрашивает, только когда версия изменилась |
| `GET /api/v1/requests/{id}/certificate` | Подписанный сертификат и цепочка УЦ (поддерживает ETag/If-None-Match) |
| `GET /api/v1/requests/{id}/agent-update` | Сведения об обновлении агента, назначенном этому устройству |
| `GET /api/v1/requests/{id}/agent-update/package/{platform}/{version}[/{target}]` | Пакет обновления агента, хранящийся на этом сервере |

## SSH (`ssh`)

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/ssh/ca-public-key` | Публичный ключ SSH CA в формате authorized-keys (для директивы `TrustedUserCAKeys` в `sshd`) |
| `GET /api/v1/ssh/krl` | Текущий SSH Key Revocation List (для директивы `RevokedKeys` в `sshd`) |

## SSH-ключи (`ssh-keys`)

Подробности модели — в [Реестре ключей](ssh/registry.md).

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/ssh-keys` | Список всех зарегистрированных SSH-ключей по парку |
| `GET /api/v1/admin/ssh-keys.csv` | То же, экспорт CSV |
| `POST /api/v1/admin/ssh-keys/{id}/approve` | Одобрение ожидающего SSH-ключа |
| `POST /api/v1/admin/ssh-keys/{id}/reject` | Отклонение ожидающего SSH-ключа |
| `POST /api/v1/admin/ssh-keys/{id}/revoke` | Отзыв активного (или отклонение ожидающего) SSH-ключа |
| `POST /api/v1/admin/ssh-keys/{id}/renew` | Продление активного SSH-ключа (новый срок действия) |
| `POST /api/v1/admin/ssh-keys/{id}/lift-fingerprint-ban` | Разрешить повторную регистрацию отозванного ключа с тем же отпечатком |
| `GET /api/v1/admin/ssh-keys/presence-gate-blocked` | Сколько устройств Windows сейчас не проходят требование подтверждения присутствия |
| `GET /api/v1/devices/{serial}/ssh-keys` | SSH-ключи, зарегистрированные одним устройством |

### Правила доступа (`ssh-access`)

Правила «кто — куда» по SSH; в админке — раздел **Правила доступа**.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/ssh-access/policy` | Действующая политика доступа |
| `POST /api/v1/admin/ssh-access/policy` | Сохранить политику новой редакцией |
| `POST /api/v1/admin/ssh-access/policy/validate` | Проверить черновик политики без сохранения |
| `GET /api/v1/admin/ssh-access/revisions` | История редакций политики |
| `GET /api/v1/admin/ssh-access/revisions/{n}` | Одна редакция |
| `POST /api/v1/admin/ssh-access/revisions/{n}/restore` | Вернуть прежнюю редакцию |
| `POST /api/v1/admin/ssh-access/check` | Проверка: пустят ли данного человека на данный сервер и по какому правилу |
| `GET /api/v1/admin/ssh-access/summary` | Решения правил за последние 24 часа |

### Разделяемые учётки (`principal-aliases`)

Разделяемая учётка — одна учётная запись на сервере (`deploy`,
`svc-backup`), за которой стоит несколько людей. В админке — раздел
**Разделяемые учётки**; он отвечает на вопрос «кто на самом деле вошёл под
общим логином».

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/principal-aliases` | Список разделяемых учёток |
| `POST /api/v1/admin/principal-aliases` | Создать разделяемую учётку |
| `DELETE /api/v1/admin/principal-aliases/{alias}` | Удалить разделяемую учётку |
| `PUT /api/v1/admin/principal-aliases/{alias}/enabled` | Включить или выключить разделяемую учётку |
| `GET /api/v1/admin/principal-aliases/{alias}/keys` | Кто стоит за учёткой: ключи и их владельцы |
| `POST /api/v1/admin/principal-aliases/{alias}/members` | Добавить участника |
| `DELETE /api/v1/admin/principal-aliases/{alias}/members/{member}` | Убрать участника |

## Keyholder API (`keyholder`)

Группа маршрутов для **целевых серверов**, а не для людей. Доступ к ней
определяется разрешёнными сетями, а не ролями; подробности и порядок
проверок — в [Реестре ключей](ssh/registry.md).

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/keyholder/keys` | Активные открытые SSH-ключи для входа (для `AuthorizedKeysCommand`) |
| `GET /api/v1/keyholder/krl` | Список отзыва для директивы `RevokedKeys` на целевом сервере |
| `GET /api/v1/keyholder/principals` | Какими именами учётных записей сертификат вправе пользоваться — проверка на лету вместо файла KRL |
| `GET /api/v1/keyholder/revocations` | Лента отзывов для сторожа сессий на целевом сервере: `sshd` проверяет право на вход один раз, а уже открытую сессию закрывает сам сервер |
| `POST /api/v1/keyholder/credential-status` | Состояние перечисленных SSH-сертификатов и ключей (действует, отозван, истёк, неизвестен) — сверка живых сессий сторожем |

Ответы `/keyholder/*` подписаны; открытый ключ подписи отдаёт
`GET /api/v1/admin/keyholder-signing-key`. Токены серверов — обычные
админские маршруты (в админке — **Настройки → SSH-доступ → Доступ серверов к
Keyholder**):

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/keyholder-token-gate` | Текущая ступень требования токена (выключен / наблюдение / обязателен) |
| `GET /api/v1/admin/keyholder-signing-key` | Открытый ключ подписи ответов Keyholder |
| `GET /api/v1/admin/keyholder-tokens` | Список токенов серверов (без значений) |
| `POST /api/v1/admin/keyholder-tokens` | Создать токен сервера |
| `PUT /api/v1/admin/keyholder-tokens/{id}/principals` | Ограничить токен списком имён учётных записей |
| `DELETE /api/v1/admin/keyholder-tokens/{id}` | Отозвать токен сервера |

## Admin — заявки и устройства

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/requests` | Список заявок на выпуск (с фильтрами) |
| `GET /api/v1/requests.csv` | То же, экспорт CSV |
| `GET /api/v1/requests/status-counts` | Число заявок по статусам в пределах фильтров списка |
| `POST /api/v1/requests/approve` | Массовое одобрение заявок |
| `POST /api/v1/requests/check-conflicts` | Проверка конфликтов серийных номеров перед массовым одобрением |
| `POST /api/v1/requests/reject` | Массовое отклонение заявок |
| `GET /api/v1/requests/{id}/enroll-key-confirmation` | Состояние подтверждения первого ключа заявки |
| `POST /api/v1/requests/{id}/confirm-enroll-key` | Подтвердить ключ заявки кодом, полученным от сотрудника (`cert-admin`, `cert-approver`) |
| `GET /api/v1/admin/nav-counters` | Счётчики ожидающих записей для бокового меню админки |
| `GET /api/v1/devices` | Список зарегистрированных устройств |
| `GET /api/v1/devices.csv` | То же, экспорт CSV |
| `GET /api/v1/devices/agent-versions` | Список встречающихся версий агента |
| `GET /api/v1/devices/{serial}/issue-history` | История выдачи сертификатов устройству |
| `POST /api/v1/devices/bulk-action` | Одно действие над несколькими устройствами: отзыв, разблокировка, снятие отметки конфликта TPM |
| `GET /api/v1/devices/{serial}/purposes` | Какие цели назначены устройству |
| `PUT /api/v1/devices/{serial}/purposes` | Назначить устройству цели |
| `POST /api/v1/devices/{serial}/purposes/{purpose}/assignment` | Назначить одну цель со сроком и причиной |
| `GET /api/v1/devices/{serial}/assign-conditions` | Условия выдачи, которые проверятся при назначении цели |
| `POST /api/v1/devices/{serial}/purposes/{purpose}/decision` | Решение по цели, запрошенной с самого устройства |
| `GET /api/v1/admin/purpose-requests` | Очередь целей, запрошенных с устройств и ждущих решения |
| `PUT /api/v1/devices/{serial}/owner` | Сменить владельца устройства |
| `POST /api/v1/devices/{serial}/owner/confirm` | Подтвердить владельца устройства |
| `POST /api/v1/devices/{serial}/owner/unconfirm` | Снять подтверждение владельца |
| `PUT /api/v1/devices/{serial}/purpose-overrides` | Разрешить или запретить цель отдельному устройству (`наследовать` / `разрешить` / `запретить`) |
| `PUT /api/v1/devices/{serial}/issue-policy-override` | Задать устройству, какие половины агента получают сертификаты, или вернуть общее значение |
| `PUT /api/v1/devices/{serial}/key-protection/{purpose}` | Назначить или снять ступень подтверждения цели одному устройству |
| `GET /api/v1/admin/rung-overrides` | Все ступени подтверждения, назначенные отдельным устройствам |
| `GET /api/v1/admin/purpose-overrides/{purpose}/cost` | Сколько устройств и разрешений затронет массовый сброс по цели |
| `DELETE /api/v1/admin/purpose-overrides/{purpose}` | Сбросить разрешения цели у всего парка |
| `GET /api/v1/devices/{serial}/logs` | Список снимков журнала устройства |
| `GET /api/v1/devices/{serial}/logs/{logId}` | Один снимок журнала (с содержимым) |
| `DELETE /api/v1/devices/{serial}/logs/{logId}` | Удалить снимок журнала |
| `POST /api/v1/devices/{serial}/request-logs` | Запросить свежий снимок журнала с устройства |
| `DELETE /api/v1/devices/{serial}/request-logs` | Отменить ожидающий запрос журнала |
| `POST /api/v1/devices/{serial}/rotate-enrollment-token` | Сменить enrollment-токен устройства |
| `POST /api/v1/devices/{serial}/token-reissue` | Разрешить устройству получить новый enrollment-токен при следующем восстановлении |
| `DELETE /api/v1/devices/{serial}/token-reissue` | Отозвать это разрешение |
| `POST /api/v1/devices/{serial}/revoke` | Отозвать все действующие сертификаты устройства и, если отозвались все, освободить место лицензии — подробнее в [Лицензировании](licensing.md#отзыв-удаление-записи-и-decommission--в-чём-разница) |
| `POST /api/v1/devices/{serial}/unblock` | Снять блокировку устройства |
| `GET /api/v1/users/{identity}/revoke-certs/preview` | Состав массового отзыва пользователя: какие сертификаты будут отозваны и отпечаток состава `plan_hash` — см. [Отзыв в два шага](#отзыв-в-два-шага-preview-и-подтверждение) |
| `POST /api/v1/users/{identity}/revoke-certs` | Отозвать все действующие сертификаты пользователя (по identity) — ровно тот состав, который показал preview; тело `{"expected_plan_hash": "<plan_hash>"}` |

### Отвязка аппаратных ключей устройства

Каждая привязка снимается отдельно. Снятие означает «Alatyr забывает
закреплённый ключ», после чего устройство закрепляет новый при следующем
обращении.

| Метод и путь | Назначение |
|---|---|
| `POST /api/v1/devices/{serial}/unbind-tpm` | Снять привязку к TPM, чтобы устройство могло закрепиться заново |
| `POST /api/v1/devices/{serial}/release-tpm-pin` | Забыть AK, подтверждённый Credential Activation, чтобы устройство аттестовалось заново |
| `POST /api/v1/devices/{serial}/clear-tpm-conflict` | Снять с устройства отметку конфликта TPM |
| `GET /api/v1/devices/{serial}/trusted-ek` | EK устройства, которому администратор доверился вручную |
| `POST /api/v1/devices/{serial}/trusted-ek` | Довериться EK устройства, у TPM которого нет сертификата EK от производителя |
| `DELETE /api/v1/devices/{serial}/trusted-ek` | Отменить это доверие |
| `GET /api/v1/devices/{serial}/enroll-keys` | Ключи заявок, закреплённые за устройством |
| `POST /api/v1/devices/{serial}/release-enroll-key` | Забыть ключ заявки, закреплённый за устройством |
| `GET /api/v1/devices/{serial}/custody-key` | Состояние ключа хранения устройства |
| `POST /api/v1/devices/{serial}/release-custody-key` | Забыть ключ хранения устройства |
| `POST /api/v1/devices/{serial}/release-continuity-key` | Сбросить ключ непрерывности устройства |
| `POST /api/v1/devices/{serial}/reset-app-attest` | Сбросить ключ Apple App Attest устройства |
| `GET /api/v1/app-attest/coverage` | Сколько компьютеров Mac уже получили ключ App Attest |

### Обновление агента (`agent-update`)

В админке — **Настройки → Агент на устройствах** и действия в карточке
устройства.

| Метод и путь | Назначение |
|---|---|
| `POST /api/v1/devices/{serial}/agent-update-task` | Назначить обновление агента одному устройству |
| `DELETE /api/v1/devices/{serial}/agent-update-task` | Отменить назначенное обновление |
| `GET /api/v1/devices/{serial}/agent-update-task/options` | На какие версии можно обновить агент этого устройства |
| `POST /api/v1/devices/agent-update-tasks` | Назначить обновление нескольким устройствам |
| `GET /api/v1/agent-update/task-versions` | Версии, доступные для обновления по всему парку |
| `GET /api/v1/settings/agent-update/waves` | Последние волны обновления |
| `POST /api/v1/settings/agent-update/waves/preview` | Предпросмотр волны: кого она затронет |
| `POST /api/v1/settings/agent-update/waves` | Назначить волну обновления |
| `POST /api/v1/settings/agent-update/impact` | Сколько устройств затронет черновик политики обновления |
| `GET /api/v1/settings/agent-update/stuck` | Устройства, не завершившие принудительное обновление |
| `GET /api/v1/settings/agent-update/releases` | Загруженные выпуски агента и источники пакетов по платформам |
| `POST /api/v1/settings/agent-update/releases` | Загрузить выпуск агента |
| `POST /api/v1/settings/agent-update/releases/bundle` | Загрузить весь выпуск агента одним архивом |
| `POST /api/v1/settings/agent-update/releases/{id}/withdraw` | Отозвать выпуск из раздачи |
| `PUT /api/v1/settings/agent-update/sources/{platform}` | Источник пакетов для платформы |

### Адресные предписания на выдачу (`issuance-directives`)

Предписание адресует цель конкретному человеку на конкретном устройстве —
чтобы заявка ушла от того, от кого ожидается, а не от того, кто первым сел за
машину. В админке — раздел **Выписанные задания**.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/issuance-directives` | Очередь предписаний по всему парку |
| `POST /api/v1/devices/{serial}/issuance-directives` | Адресовать цель человеку на этом устройстве |
| `GET /api/v1/devices/{serial}/issuance-directives` | Предписания одного устройства |
| `DELETE /api/v1/admin/issuance-directives/{id}` | Отменить предписание |

## Admin — сертификаты и аудит

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/certificates/{serial}/bundle` | Скачать сертификат с цепочкой как ZIP |
| `GET /api/v1/certificates/{serial}/revoke-preview` | Что будет отозвано вместе с сертификатом (другие действующие сертификаты на том же ключе) и отпечаток состава `plan_hash` |
| `POST /api/v1/certificates/{serial}/revoke` | Отозвать сертификат вместе с показанным составом; тело `{"reason": "…", "expected_plan_hash": "<plan_hash>"}` (`reason` необязателен) |
| `POST /api/v1/requests/{id}/ca-revoke-confirm` | Подтвердить отзыв в УЦ по списку отзыва самого УЦ (для издателя, который отзывать не умеет) |
| `PUT /api/v1/certificates/{serial}/key-protection` | Назначить конкретному сертификату ступень подтверждения владельца |
| `GET /api/v1/ca/root-fingerprint` | Отпечатки корневых сертификатов для установщика агента (`ALATYR_CA_FINGERPRINT`) |
| `GET /api/v1/audit` | Список записей аудита |
| `GET /api/v1/audit.csv` | То же, экспорт CSV |
| `GET /api/v1/admin/stats` | Данные раздела **Метрики** |

!!! note "Отзыв там, где издатель отзыва не умеет"
    У SCEP операции отзыва нет. Запрос всё равно выполняется: сертификат в
    Alatyr помечается отозванным, а в ответе приходит
    `ca_revoke_unsupported=true` и предупреждение — **на стороне внешнего УЦ
    сертификат остаётся действительным**, отзовите его там по серийному
    номеру. Когда УЦ опубликует список отзыва, подтвердите отзыв
    (`POST /api/v1/requests/{id}/ca-revoke-confirm`, в админке — кнопка
    **«Проверить отзыв в УЦ»** в карточке сертификата). Ответ `404` приходит,
    только если серийный номер неизвестен ни издателю, ни базе. Подробнее —
    [Известные ограничения](limitations.md#scep).

## Отзыв в два шага: preview и подтверждение

Отзыв сертификата и массовый отзыв сертификатов пользователя подтверждают
**конкретный состав**. Отзыв сертификата снимает и
другие действующие сертификаты на том же ключе, в том числе чужие: на
переданном другому сотруднику устройстве это может быть сертификат нового
владельца. Поэтому сначала запрашивается состав, затем отзывается ровно он.

1. `GET /api/v1/certificates/{serial}/revoke-preview` (один сертификат) или `GET /api/v1/users/{identity}/revoke-certs/preview`
   (пользователь) — список того, что будет отозвано, с владельцем и
   устройством каждого сертификата, и `plan_hash`.
2. `POST /api/v1/certificates/{serial}/revoke` или `POST /api/v1/users/{identity}/revoke-certs` с `expected_plan_hash`, равным полученному
   `plan_hash`. Сервер ещё раз строит состав и отзывает его, только если он
   не изменился.

```bash
HASH=$(curl -s -H "Authorization: Bearer $TOKEN" \
  "https://alatyr.example.com/api/v1/users/alice@corp.example/revoke-certs/preview" | jq -r .plan_hash)
curl -s -X POST -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d "{\"expected_plan_hash\": \"$HASH\"}" \
  "https://alatyr.example.com/api/v1/users/alice@corp.example/revoke-certs"
```

`plan_hash` — непрозрачная строка: передавайте её как есть.

| Ответ | Что значит | Что делать |
|---|---|---|
| `200` | Отозван весь состав | — |
| `207` | Часть сертификатов не отозвана — у каждого в ответе свой исход. Исход `not attempted: …` значит, что массовый отзыв не уложился в отведённое время (5 минут) и до этого сертификата не дошёл | Повторите оба шага: новый preview назовёт только оставшееся |
| `409` | Состав изменился с момента preview (например, выдан новый сертификат на том же ключе). В теле — `plan` с новым составом. Ничего не отозвано | Проверьте новый состав и подтвердите его новым `plan_hash` |
| `422` | Состав слишком велик для одного подтверждения: больше 10 000 сертификатов вместе с сертификатами на тех же ключах или сертификаты пользователя на более чем 1000 устройствах и целях. Ничего не отозвано | Отзывайте по устройству (`POST /api/v1/devices/{serial}/revoke`) или по отдельным сертификатам |
| `428` | Нет `expected_plan_hash`. Ничего не отозвано | Сначала запросите preview |

Скрипты увольнения сотрудников и интеграции должны выполнять оба шага:
запрос отзыва без `expected_plan_hash` ничего не отзывает.

## Admin — сети

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/networks` | Список корпоративных сетей (Wi-Fi и проводные) |
| `GET /api/v1/admin/networks.csv` | То же, экспорт CSV |
| `POST /api/v1/admin/networks` | Создать сеть (Wi-Fi или проводную) |
| `DELETE /api/v1/admin/networks/{id}` | Полностью удалить сеть |
| `POST /api/v1/admin/networks/{id}/disable` | Выключить сеть (запись сохраняется) |
| `POST /api/v1/admin/networks/{id}/restore` | Включить ранее выключенную сеть |
| `PUT /api/v1/admin/networks/{id}/agent-profile-disabled` | Не ставить профиль сети через агента на Windows и Linux |
| `PUT /api/v1/admin/networks/{id}/macos-agent-profile-disabled` | Не ставить профиль сети через агента на macOS |
| `PUT /api/v1/admin/networks/{id}/radius-server-names` | Имена RADIUS-сервера для этой сети |
| `PUT /api/v1/admin/networks/{id}/radius-trusted-roots` | Доверенные корневые сертификаты RADIUS-сервера сети |

Что означают эти настройки и как их задают в админке — [Wi-Fi и проводной
802.1X](wifi/index.md).

## Admin — доступ к Kubernetes

Реестр кластеров: что именно поедет на устройство, к какому кластеру и под
каким субъектом. Как это настраивается — [Доступ к
Kubernetes](k8s/setup.md#шаг-4-заведите-кластеры-в-реестре).

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/k8s-clusters` | Реестр кластеров Kubernetes |
| `POST /api/v1/admin/k8s-clusters` | Завести кластер |
| `PUT /api/v1/admin/k8s-clusters/{id}` | Изменить кластер |
| `DELETE /api/v1/admin/k8s-clusters/{id}` | Удалить кластер |

### Выдача credential для Kubernetes

| Метод и путь | Назначение |
|---|---|
| `POST /api/v1/k8s/credential` | Выдать эфемерный клиентский сертификат для кластера (10 минут) |

Этот маршрут **обслуживает отдельный слушатель** со взаимным TLS, а не
общий HTTP-слушатель сервера. Bearer-токен и разрешённые сети Keyholder к
нему не относятся: клиент предъявляет сертификат, и им же определяется, кто
просит. Настройка —
[Доступ к Kubernetes](k8s/setup.md#шаг-3-включите-брокер-на-сервере-alatyr).

## Admin — пользователи

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/users` | Список пользователей с ролями |
| `GET /api/v1/users.csv` | То же, экспорт CSV |
| `POST /api/v1/users/local` | Создать локального пользователя (вход по паролю) |
| `PUT /api/v1/users/{email}/roles` | Назначить роли пользователю |
| `PUT /api/v1/users/{email}/enabled` | Включить или заблокировать пользователя |
| `PUT /api/v1/users/{email}/password` | Сброс пароля локального пользователя администратором |

## Сервисные аккаунты (`service-accounts`)

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/service-accounts` | Список сервисных аккаунтов |
| `GET /api/v1/service-accounts.csv` | То же, экспорт CSV |
| `POST /api/v1/service-accounts` | Создать сервисный аккаунт |
| `POST /api/v1/service-accounts/{id}/rotate-token` | Выпустить аккаунту новый токен взамен прежнего |
| `PUT /api/v1/service-accounts/{id}/enabled` | Включить или выключить сервисный аккаунт |
| `PUT /api/v1/service-accounts/{id}/allowed-purposes` | Какие цели этому токену разрешено одобрять автоматически |
| `DELETE /api/v1/service-accounts/{id}` | Удалить сервисный аккаунт |

## Вебхуки (`webhooks`)

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/webhooks` | Список вебхуков |
| `POST /api/v1/admin/webhooks` | Создать вебхук |
| `PUT /api/v1/admin/webhooks/{id}` | Изменить вебхук |
| `DELETE /api/v1/admin/webhooks/{id}` | Удалить вебхук |
| `PUT /api/v1/admin/webhooks/{id}/enabled` | Включить или выключить вебхук |
| `POST /api/v1/admin/webhooks/{id}/test` | Отправить тестовую доставку |
| `GET /api/v1/admin/webhooks/{id}/deliveries` | Постраничный журнал доставок вебхука — см. [Эксплуатация](operations.md#мониторинг-webhook-очереди-outbox) |

## Настройки (`settings`)

Маршруты разделов **Настройки** админки.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/settings/system` | Системные настройки |
| `PUT /api/v1/settings/system` | Изменить системные настройки |
| `GET /api/v1/settings/issuers` | Издатели целей: какой УЦ подписывает каждую цель (по одному профилю на цель) |
| `GET /api/v1/settings/issuers/{purpose}` | Профиль УЦ одной цели |
| `PUT /api/v1/settings/issuers/{purpose}` | Создать или изменить профиль УЦ цели |
| `POST /api/v1/settings/issuers/{purpose}/test-connection` | Проверить соединение с УЦ цели |
| `GET /api/v1/settings/purpose-policy` | Ступени выдачи по целям (например, «Только назначенным») |
| `PUT /api/v1/settings/purpose-policy/{purpose}` | Задать или сбросить ступени выдачи цели |
| `GET /api/v1/settings/purpose-rung-os` | Ступени подтверждения по целям и ОС |
| `PUT /api/v1/settings/purpose-rung-os/{purpose}` | Задать или сбросить ступени подтверждения цели по ОС |
| `GET /api/v1/settings/targets/{purpose}/changes` | Журнал изменений настроек цели |
| `GET /api/v1/settings/device-offline` | Порог «агент не на связи» |
| `PUT /api/v1/settings/device-offline` | Изменить этот порог |
| `GET /api/v1/settings/app-attest-dead-key-ticks` | Порог, после которого ключ App Attest считается неработающим |
| `PUT /api/v1/settings/app-attest-dead-key-ticks` | Изменить этот порог |
| `GET /api/v1/settings/device-binding/coverage` | Сколько устройств каждой платформы уже привязали ключ |
| `GET /api/v1/settings/platform-update` | Уведомление о доступном обновлении сервера и админки |

## Проверка владения устройством (`corp-verify`)

В админке — **Настройки → Доверие к устройству → Автоодобрение по сервисным
аккаунтам**.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/admin/corp-allowlist` | Список разрешённых устройств |
| `POST /api/v1/admin/corp-allowlist` | Добавить устройство в список |
| `DELETE /api/v1/admin/corp-allowlist/{serial}` | Убрать устройство из списка |
| `GET /api/v1/settings/sa-auto-approve` | Стратегия проверки владения для автоодобрения сервисными аккаунтами |
| `PUT /api/v1/settings/sa-auto-approve` | Изменить стратегию |

## Аутентификация источника заявки (`enroll-source-auth`)

В админке — **Настройки → Доверие к устройству → Регистрация: кого пускаем в
систему**.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/settings/enroll-source-auth` | Режим аутентификации источника |
| `PUT /api/v1/settings/enroll-source-auth` | Изменить режим |
| `GET /api/v1/settings/enroll-source-auth/impact` | Сколько устройств, выходивших на связь, получили бы отказ при заданной минимальной версии агента |

Nonce для подписи источника выдаёт `POST /api/v1/enroll/source-nonce` — он в
таблице агентских маршрутов выше.

## Лицензия (`license`)

Лимит, статусы, вывод устройства из учёта и восстановление журнала учёта —
в [Лицензировании](licensing.md). В админке — **Настройки → Лицензия**.

| Метод и путь | Назначение |
|---|---|
| `GET /api/v1/license/status` | Статус лицензии |
| `POST /api/v1/license/activate` | Активировать лицензию |
| `POST /api/v1/license/attest` | Аттестация лицензии (вызывает агент) |
| `POST /api/v1/license/decommission` | Вывести устройство из лицензионного учёта |
| `POST /api/v1/license/reanchor` | Перепривязать журнал учёта лицензии |

## Публичные и служебные

| Метод и путь | Назначение |
|---|---|
| `GET /health` | Проверка живости процесса |
| `GET /metrics` | Метрики Prometheus — см. [Эксплуатация](operations.md#метрики-prometheus) |
| `GET /swagger/` | Интерактивная спецификация OpenAPI этого же сервера |
| `GET /api/v1/version` | Версия сервиса (для корреляции с логами, см. [Логирование](logging.md)) |
| `GET /api/v1/features` | Какие функции включены на сервере |
| `GET /api/v1/issuer` | Возможности активного издателя (например, умеет ли он отзывать) |
| `GET /api/v1/admin/upgrade-readiness` | Всегда отвечает `410`: признак сервера 1.7.0 для проверки перед обновлением из набора развёртывания |

!!! warning "`/metrics` не аутентифицируется"
    Это сделано намеренно: у сборщика Prometheus нет учётных данных, а
    эндпоинт за аутентификацией тихо перестают собирать. Идентификаторов
    устройств и людей там нет по построению, но объём запросов и доля ошибок
    — тоже сведения о развёртывании. Закрывайте его на уровне ingress, как
    любой внутренний адрес: сам обработчик этого сделать не может.
