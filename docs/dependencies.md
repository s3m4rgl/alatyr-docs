---
description: "Какие зависимости набор развёртывания Alatyr поднимает сам (встроенные), а какие берёт ваши (внешние): PostgreSQL, Vault с PKI, сертификат админки, вход через Keycloak, каталог AD. Переключатель COMPOSE_PROFILES, подготовка и проверка до подъёма."
---

# Встроенное или внешнее

Серверу Alatyr нужны база PostgreSQL и Vault с PKI. Набор развёртывания из
выпуска (`alatyr-deploy-<версия>.tar.gz`) поднимает их сам — это встроенные
PostgreSQL и Vault, они входят в поставку Alatyr. Если база и Vault у вас уже
есть, набор подключается к ним — это внешние PostgreSQL и Vault. Выбор
делается в `.env` набора, файлы compose не правятся. Что относится к поставке
Alatyr, что ваше, а что принадлежит третьим сторонам, — в разделе
[кто есть кто](index.md#кто-есть-кто).

## Чьё, кто ставит и обслуживает

| Зависимость | Чьё | Кто ставит | Кто обслуживает (обновления, резервные копии) |
|---|---|---|---|
| Сервер Alatyr и админка | поставка Alatyr | вы, сценарием `./first-up.sh` набора | вы, новыми выпусками Alatyr |
| Встроенный PostgreSQL (профиль `bundled-postgres`) | поставка Alatyr | набор развёртывания, сам | вы: резервные копии базы — по `UPGRADE.md` набора |
| Внешний PostgreSQL | ваше | администратор вашей базы | администратор вашей базы |
| Встроенный Vault (профиль `bundled-vault`) | поставка Alatyr | набор развёртывания, сам | вы: резервные копии тома `vault_data` — по `UPGRADE.md` набора |
| Внешний Vault | ваше | администратор вашего Vault | администратор вашего Vault |
| Сертификат админки | при `ALATYR_TLS=on` выпускает встроенный или внешний Vault; при `ALATYR_TLS=files` — ваш УЦ | служба `tls-cert` набора; либо вы кладёте файлы в `./tls` | служба `tls-cert` продлевает сама; файлы в `./tls` — вы |
| Keycloak для входа в админку | ваше; встроенный Keycloak набора — только для ознакомления | администратор вашего Keycloak | администратор вашего Keycloak |
| Домен Active Directory, NDES, ADCS | ваше | администратор вашего домена | администратор вашего домена |
| Образы `s3m4rgl/alatyr-server`, `s3m4rgl/alatyr-frontend` | поставка Alatyr; скачиваются с Docker Hub (третья сторона) | набор развёртывания, при первом подъёме | новые образы приходят с новым набором Alatyr |
| Docker 24.0+ и Docker Compose 2.20+ | ваше | вы | вы |

## Одна строка выбирает состав

```bash
COMPOSE_PROFILES=bundled-postgres,bundled-vault   # встроенные база и Vault — умолчание
```

Профиль в списке — набор поднимает встроенную службу. Убрали профиль — служба не
поднимается, а в `.env` заполняется подключение к внешней базе или
внешнему Vault. Остальное (миграции базы, настройка Vault, профили издателей,
сертификат админки) работает в обоих режимах: те же службы набора ходят либо
во встроенные базу и Vault, либо во внешние.

| Профиль | Что поднимает набор |
|---|---|
| `bundled-postgres` | встроенный PostgreSQL: служба `postgres`, том `postgres_data` |
| `bundled-vault` | встроенный Vault с PKI: службы `vault` и `pki-public`, том `vault_data` |

Сочетания:

```bash
COMPOSE_PROFILES=bundled-postgres,bundled-vault   # встроенные база и Vault
COMPOSE_PROFILES=bundled-vault                    # база внешняя, Vault встроенный
COMPOSE_PROFILES=bundled-postgres                 # Vault внешний, база встроенная
COMPOSE_PROFILES=                                 # внешние база и Vault
```

## Что подготовить

| Зависимость | Встроенное (по умолчанию) | Внешнее: что вписать в `.env` | Что подготовить заранее |
|---|---|---|---|
| PostgreSQL | профиль `bundled-postgres` | `ALATYR_DB_HOST`, `ALATYR_DB_PORT`, `ALATYR_DB_NAME`, `ALATYR_DB_USER`, `ALATYR_DB_PASSWORD`, `ALATYR_DB_SSLMODE`, `ALATYR_DB_SSLROOTCERT` | PostgreSQL 13 или новее (проверено на 15); база и её владелец — [ниже](#внешний-postgresql); доступ по сети с машины набора; резервные копии делает администратор вашей базы |
| Vault и PKI | профиль `bundled-vault` | `ALATYR_OWN_VAULT_ADDR`, `ALATYR_VAULT_CA_FILE` и учётка: одноразовый `ALATYR_VAULT_ADMIN_TOKEN` **или** `ALATYR_VAULT_ROLE_ID` + `ALATYR_VAULT_SECRET_ID` | Vault 1.11 или новее (проверено на 1.17), распечатанный; `OWN-VAULT.md` в архиве набора; адрес списков отзыва открывается из сети агентов — [ниже](#адрес-pki-в-сертификатах) |
| Сертификат админки | `ALATYR_TLS=on`: выпускает служба `tls-cert` издателем `pki_web` — во встроенном Vault или во внешнем | `ALATYR_TLS=files` (сертификат вашего УЦ в `./tls`) или `ALATYR_TLS=off` (TLS на вашем обратном прокси) | файлы `./tls/cert.pem` и `./tls/key.pem`; либо прокси и его адрес в `ALATYR_EXTRA_ORIGINS` — [Установка → сертификат для админки](installation.md#свой-сертификат-для-админки) |
| Вход через IdP (Keycloak, OIDC) | по умолчанию вход только по паролю; встроенный Keycloak — накладка для ознакомления | накладка `docker-compose.keycloak.yml` и `ALATYR_KEYCLOAK_*` | реалм и клиент в вашем Keycloak — `KEYCLOAK.md` в архиве набора |
| Каталог AD, NDES | в наборе их нет | `ALATYR_DIRECTORY_*`, `ALATYR_SCEP_*`, корень ЦС домена в `./trust` | [Вход в домен по смарт-карте](ad-logon/setup.md) |

**Корни ваших УЦ** (TLS базы, TLS Vault, TLS Keycloak, ЦС домена)
кладутся в каталог `./trust` рядом с `docker-compose.yml` с правами `644` —
сервер Alatyr в контейнере работает не от вашего пользователя.
В `.env` вписывается путь **внутри** контейнера: `/etc/alatyr/trust/<файл>`,
например `ALATYR_KEYCLOAK_CA_FILE=/etc/alatyr/trust/keycloak-ca.pem`.

**Docker Compose 2.20 или новее.** Зависимость от выключенной службы в
`docker-compose.yml` помечена `required: false`, и Compose старее отвергает
файл целиком — в том числе со встроенными базой и Vault. `first-up.sh`
проверяет версию до подъёма; проверить самому — `docker compose version`.

## Выбор проверяется до подъёма

Служба `deps-check` сверяет строку `COMPOSE_PROFILES` с переменными
подключения и отказывает, назвав причину: внешняя база без `ALATYR_DB_HOST`,
внешний Vault без `ALATYR_OWN_VAULT_ADDR`, встроенный и внешний Vault одновременно,
неизвестный профиль, половина учётки AppRole, нечитаемый корень УЦ,
недоступная база или вход в неё не тем TLS, ключ `./tls/key.pem` не от
сертификата. Остальные службы её ждут, и `docker compose up -d` отвечает
ошибкой с её именем:

```bash
docker compose logs deps-check
# [deps-check] PostgreSQL: внешний, db.corp.example:5432, база alatyr, пользователь alatyr, sslmode=verify-full
# [deps-check] Vault: внешний, https://vault.corp.example:8200; учётка сервера — AppRole из ...
# [deps-check] выбор согласован
```

`./first-up.sh` проверяет то же самое ещё до `docker compose` и пароль
внешней базы не придумывает: его задаёт администратор базы.

**Проверить `.env`, ничего не поднимая.** Из каталога набора:

```bash
docker compose config -q
```

Тишина — все обязательные переменные заданы. Иначе compose называет
переменную, например «задайте ALATYR_SCEP_ENC_KEY в .env». Пустые секреты
(пароли, ключи шифрования) `./first-up.sh` при первом запуске заполняет сам и
заданные вами значения не меняет, поэтому первый подъём делайте им, а не
голым `docker compose up`. Признак успеха — блок в конце его вывода: адрес
админки и учётные данные администратора. Блок показывается один раз,
сохраните его сразу. Дальше — `docker compose ps`: все службы `running` или
`healthy`, ничего в перезапуске.

<a id="ваш-postgresql"></a>

## Внешний PostgreSQL

Администратор вашей базы заводит пользователя и базу, владельцем которой он будет.
Таблицы, индексы и расширение `pgcrypto` сервер создаёт сам при первом
старте (с PostgreSQL 13 расширение доверенное, и владельцу базы права
суперпользователя для этого не нужны):

```sql
CREATE ROLE alatyr LOGIN PASSWORD '<пароль>';
CREATE DATABASE alatyr OWNER alatyr;
-- PostgreSQL 12 и старее: CREATE EXTENSION pgcrypto; в базе alatyr от суперпользователя
```

В `.env`:

```bash
COMPOSE_PROFILES=bundled-vault
ALATYR_DB_HOST=db.corp.example
ALATYR_DB_PORT=5432
ALATYR_DB_NAME=alatyr
ALATYR_DB_USER=alatyr
ALATYR_DB_PASSWORD=<пароль>                          # любой, спецсимволы экранирует сервер
ALATYR_DB_SSLMODE=verify-full                        # умолчание для внешней базы
ALATYR_DB_SSLROOTCERT=/etc/alatyr/trust/db-ca.pem    # корень УЦ сертификата базы
```

**TLS до внешней базы — по умолчанию `verify-full`**: имя и сертификат базы
проверяются по корню из `ALATYR_DB_SSLROOTCERT`. Допустимы `verify-full`,
`verify-ca` и `require`; `allow` и `prefer` отвергаются — они молча
откатываются на открытый текст. Без TLS (`disable`) — только написанным в
`.env` явно, и `deps-check` предупреждает об этом при каждом подъёме.
Заданный, но нечитаемый `ALATYR_DB_SSLROOTCERT` — отказ запуска сервера с
именем переменной. Встроенная база (`bundled-postgres`) ходит без TLS внутри
сети compose.

Резервные копии внешней базы набор не снимает: перед обновлением их
делает администратор вашей базы обычной процедурой (`pg_dump`).

### База на той же машине, что и набор

Сервер работает в контейнере: `localhost` или `127.0.0.1` в
`ALATYR_DB_HOST` — это сам контейнер, а не машина. Нужно четыре вещи.

1. **`ALATYR_DB_HOST`** — адрес машины, достижимый из сети набора: её адрес в
    локальной сети или шлюз сети набора (обычно первый адрес подсети,
    `198.18.231.1` по умолчанию). Шлюз показывает
    `docker network inspect alatyr_default -f '{{(index .IPAM.Config 0).Gateway}}'`.
    Имени `host.docker.internal` набор не заводит, а на Linux само оно не
    работает.
2. **PostgreSQL слушает этот адрес**, а не только localhost:
    `listen_addresses = 'localhost,198.18.231.1'` (или адрес машины) в
    `postgresql.conf`, затем перезапуск PostgreSQL.
3. **`pg_hba.conf` пускает службы набора.** Они получают адреса из диапазона
    `ALATYR_NET_IP_RANGE` (по умолчанию `198.18.231.128/25`), шире открывать не
    нужно:

    ```
    host  alatyr  alatyr  198.18.231.128/25  scram-sha-256
    ```

    затем `SELECT pg_reload_conf();`. Задали другую подсеть (ниже, «Сеть
    набора») — впишите её диапазон.
4. **Межсетевой экран машины** (nftables, firewalld) пропускает `5432/tcp`
    из подсети набора.

Что не так — видно в `docker compose logs deps-check server`:

| В логе | Причина |
|---|---|
| `connection refused` | база не слушает этот адрес, или порт режет межсетевой экран |
| `no pg_hba.conf entry for host "198.18.231.…"` | адрес службы не вписан в `pg_hba.conf` |
| `password authentication failed` | пароль в `.env` не тот |

## Сеть набора

Службы набора живут в сети compose `alatyr_default` с подсетью
`198.18.231.0/24`: это диапазон для испытаний (RFC 2544), он вне пулов,
которые docker раздаёт сам, и почти не встречается в корпоративных сетях.
Если под docker у вас выделена другая подсеть или эта занята (docker отвечает
«Pool overlaps with other one on this address space»), задайте её в `.env`:

```bash
ALATYR_NET_SUBNET=10.200.0.0/24       # ваша подсеть под docker
ALATYR_NET_IP_RANGE=10.200.0.128/25   # часть подсети, из которой docker раздаёт адреса службам
ALATYR_NET_WEB_IP=10.200.0.10         # в подсети, но вне ALATYR_NET_IP_RANGE
ALATYR_NET_UI_IP=10.200.0.11          # то же
```

Адреса `web` и `ui` закреплены не просто так: сервер верит заголовку
`X-Forwarded-For` только от них, и список доверенных прокси следует за этими
двумя значениями сам. Сеть уже поднятой установки пересоздаётся командой
`docker compose down` (без `-v`: данные в томах остаются) и следующим
`./first-up.sh`. Всё, что пускает набор по адресу (`pg_hba.conf` внешней базы,
межсетевой экран, политики внешнего Vault), пишите под ту подсеть, на которой
набор будет работать.


<a id="ваш-vault"></a>

## Внешний Vault

Встроенный Vault выключается тем, что из `COMPOSE_PROFILES` убирается
`bundled-vault`. Службы `vault` и `pki-public` тогда не поднимаются, а
`vault-init`, `tls-cert` и сервер ходят во внешний Vault.

```bash
COMPOSE_PROFILES=bundled-postgres                     # база встроенная, Vault внешний
ALATYR_OWN_VAULT_ADDR=https://vault.corp.example:8200
ALATYR_VAULT_CA_FILE=/etc/alatyr/trust/vault-ca.pem   # если TLS Vault не от публичного УЦ
ALATYR_VAULT_ADMIN_TOKEN=<токен>                      # или две строки AppRole ниже
#ALATYR_VAULT_ROLE_ID=<role_id>
#ALATYR_VAULT_SECRET_ID=<secret_id>
```

Учётку выбирают одним из двух способов — это **альтернативы**, а не шаги
одного сценария.

!!! tip "Какой способ выбрать"
    **Движки, роли и политику во внешнем Vault заводит его администратор — способ 2 (AppRole),
    `ALATYR_VAULT_ADMIN_TOKEN` не нужен и не задаётся.** В Vault набор тогда
    не пишет ничего, имена точек и ролей выбираете вы, роли можно сузить.

    Способ 1 (токен) нужен, только если Vault должен настроить сам набор.
    Если во внешнем Vault уже заведены такие движки и политики, токен их не подхватывает:
    подъём останавливается с перечнем найденного. А с `ALATYR_VAULT_ADOPT=1`
    набор примет найденное и **перезапишет** роли и политики
    `alatyr-server`/`alatyr-tls` широкими, как во встроенном Vault, —
    ваши ограничения ролей пропадут.

### Способ 1. Токен администратора, разово

`ALATYR_VAULT_ADMIN_TOKEN` — токен с правом заводить движки, политики и
AppRole. Служба `vault-init` выполняет против внешнего Vault тот же сценарий,
что против встроенного: промежуточный УЦ на каждую цель (`pki_wifi`,
`pki_user_mtls`, `pki_vpn`, `pki_k8s`, `pki_web`) под корнем `pki`, роли,
движок SSH, политики `alatyr-server` и `alatyr-tls`, обе AppRole — и кладёт
учётки служб на тома. Переопределённые `ALATYR_VAULT_PKI_MOUNT` /
`ALATYR_VAULT_PKI_ROLE` с этим способом не работают — другие имена точки и роли
задают вторым способом.

**Существующее — только с явного согласия.** Перед первой записью
`vault-init` перечисляет движки, политики и AppRole внешнего Vault. Если там
уже есть что-то из `pki`, `pki_*`, `ssh-client-signer`, политик или AppRole
`alatyr-server` и `alatyr-tls`, а заводил их не этот набор, подъём
останавливается с перечнем найденного, и в Vault не записывается ничего:

```
ОТКАЗ: в Vault https://vault.corp.example:8200 уже есть то, что набор завёл бы сам:
    движок pki/
    политика alatyr-server
```

Принять найденное (например, это прежняя установка Alatyr) —
`ALATYR_VAULT_ADOPT=1` в `.env` и снова `docker compose up -d`. С флагом:

- корневой движок `pki`, заведённый не набором, **не меняется** — ни срок,
  ни адреса, ни издатели; промежуточные УЦ набора подписываются вашим
  корнем;
- роли и политики `alatyr-*` перезаписываются такими же, как во встроенном
  Vault; суженные роли — только вторым способом;
- прежние `secret_id` ролей `alatyr-server` и `alatyr-tls` уничтожаются,
  когда набор выписывает новые. Без флага уничтожаются только те, что выписал
  сам набор, остальные `vault-init` лишь называет;
- решение «корень `pki` заведён не набором» запоминается и действует на всех следующих
  подъёмах, с флагом и без.

**После первого подъёма токен убирают:**

1. удалите из `.env` строки `ALATYR_VAULT_ADMIN_TOKEN` и `ALATYR_VAULT_ADOPT`;
2. выполните `docker compose up -d` — `vault-init` пересоздастся и проверит
   учётки служб на томах уже без токена;
3. администратор Vault отзывает токен: `vault token revoke <токен>`.

`first-up.sh` напоминает об этом, пока строка с токеном остаётся в `.env`.

### Способ 2. Подготовка администратором Vault

Администратор вашего Vault заводит промежуточные УЦ целей, роли, политику и AppRole
`alatyr-server` по разделу 1 `OWN-VAULT.md` из архива набора, а в `.env`
вписываются `ALATYR_VAULT_ROLE_ID` и `ALATYR_VAULT_SECRET_ID`. В Vault набор
тогда не пишет ничего: `vault-init` кладёт учётку на том сервера и проверяет
её входом и правами — подпись по роли цели `wifi` обязана быть разрешена,
подпись промежуточных УЦ запрещена, политики `root` быть не должно. Не
прошло — подъём останавливается с ответом Vault
(`docker compose logs vault-init`).

Сертификат админки из внешнего Vault (`ALATYR_TLS=on`) при этом способе
требует второй AppRole — `alatyr-tls` с правом выпуска по `pki_web`
(`ALATYR_VAULT_TLS_ROLE_ID` / `ALATYR_VAULT_TLS_SECRET_ID`); без неё —
`ALATYR_TLS=files` или `off`.

<a id="свои-имена-точек-и-ролей"></a>

### Другие имена точек и ролей

Переименовать точки монтирования и роли можно только способом 2. Где
задаётся каждое имя:

| Имя по умолчанию | Чьё | Где переопределяется |
|---|---|---|
| `pki_wifi` / `alatyr` | цель `wifi` | `ALATYR_VAULT_PKI_MOUNT` / `ALATYR_VAULT_PKI_ROLE` в `.env`, `ALATYR_ISSUER_WIFI_VAULT_MOUNT` / `ALATYR_ISSUER_WIFI_VAULT_ROLE` в `issuers.env` или профиль издателя `wifi` в админке |
| `pki_user_mtls` / `user-mtls`, `pki_vpn` / `vpn`, `pki_k8s` / `k8s`, `ssh-client-signer` / `ssh-user` | цели `user_mtls`, `vpn`, `k8s`, `ssh` | `ALATYR_ISSUER_<ЦЕЛЬ>_VAULT_MOUNT` / `ALATYR_ISSUER_<ЦЕЛЬ>_VAULT_ROLE` в `issuers.env` (например, `ALATYR_ISSUER_VPN_VAULT_MOUNT`) или профиль издателя цели в админке, поля **Vault mount** и **Vault role** |
| `alatyr-server` | политика сервера | пути в ней пишутся под ваши имена: `<mount>/sign/<role>`, `<mount>/revoke`, `<mount>/crl/rotate`, `<mount>/roles/<role>` для каждой цели |
| `pki_web` / `web` | сертификат админки (`ALATYR_TLS=on`) | **не переопределяется**: путь `pki_web/issue/web` в наборе постоянный. Если имена другие — `ALATYR_TLS=files` (сертификат вашего УЦ) или `ALATYR_TLS=off` (TLS на вашем обратном прокси) |

### Проверить подключение

```bash
docker compose logs vault-init | grep 'alatyr-server'
#   alatyr-server: политики [alatyr-server default]; pki_wifi/sign/alatyr — разрешён, pki/root/sign-intermediate — запрещён
docker compose logs server | grep 'vault auth'
# "msg":"vault auth: AppRole"
```

**Подключение к Vault — отдельное у каждой цели.** Общие переменные `VAULT_*`
относятся только к цели `wifi`. Адрес, учётку, точку и роль другой цели
задают поля её профиля издателя в админке или строки
`ALATYR_ISSUER_<ЦЕЛЬ>_<ПОЛЕ>` в файле `issuers.env` рядом с `.env`. Поле,
заданное в `issuers.env`, в админке доступно только для чтения; после правки
файла — `docker compose up -d server`. `issuers.env` заводит `./first-up.sh`
из образца `issuers.env.example`; храните его в резервной копии вместе с
`.env`.

Издатели целей в админке — [Установка → Шаг 4](installation.md#шаг-4-направьте-цели-в-их-издатели).

## Адрес PKI в сертификатах

**Списки отзыва (CRL) и сертификаты УЦ отдаёт Vault, а не сервер Alatyr.**
Сервер списков не выпускает и по адресу из сертификата не отвечает: отзыв из
админки он передаёт в Vault, а агентам Alatyr приносит копии списков по
API сервера, прочитав их из того же Vault. Со встроенным Vault списки наружу
публикует служба `pki-public` набора, с внешним — сам внешний Vault.

Каждый выданный сертификат несёт внутри адреса **AIA** (`CA Issuers`, где
взять сертификат издателя) и **CRL** (точка распространения списка отзыва).
Клиент — macOS, Windows, приёмник — ходит по ним при проверке цепочки,
поэтому адрес обязан разрешаться и открываться **из сети клиентов**, а не
только с сервера.

**Никогда — внутреннее имя службы.** Имя контейнера или службы кластера
(`vault`, `<релиз>-vault`, `vault.<ns>.svc`), `localhost` или `127.0.0.1`
снаружи не разрешаются, и тогда:

- macOS ждёт таймаута разрешения имени — около **5 секунд на каждое новое
  mTLS-соединение** с клиентским сертификатом; снаружи это выглядит как
  «долго не спрашивает Touch ID или PIN»;
- Windows отказывает в проверке отзыва
  (`CERT_TRUST_REVOCATION_STATUS_UNKNOWN`).

**Где задаётся:**

| Установка | Откуда берётся адрес |
|---|---|
| Набор развёртывания, встроенный Vault (`bundled-vault`) | `ALATYR_PKI_PUBLIC_ADDR` в `.env` — адрес машины с портом `ALATYR_PKI_PORT` (`8200`), по нему списки отзыва и сертификаты УЦ отдаёт служба `pki-public`. `first-up.sh` вписывает его сам или спрашивает, если у машины несколько адресов |
| Набор развёртывания, внешний Vault, способ 1 (токен администратора) | `vault-init` пишет в `<mount>/config/urls` `ALATYR_PKI_PUBLIC_ADDR`, а если он пуст — `ALATYR_OWN_VAULT_ADDR`. Здесь это адрес **внешнего Vault**, каким его видят устройства, а не машины Alatyr. Пишется, пока токен в `.env`; адреса корня `pki`, заведённого не набором, не трогаются |
| Внешний Vault, способ 2 и Helm-чарт | администратор вашего Vault, `<mount>/config/urls` каждой точки PKI (переменная `PKI_ADDR` в разделе 1 `OWN-VAULT.md`). `ALATYR_PKI_PUBLIC_ADDR` при способе 2 **не используется** — оставьте пустым. Helm-чарт этот адрес не задаёт — он настраивается там же, в `<mount>/config/urls` вашего Vault |

**Отключать `config/urls` во внешнем Vault не нужно** — наоборот, туда пишется
его адрес, который открывается с устройств. Очищать его стоит только
в одном случае: такого адреса нет вовсе (ниже).

**Пустой адрес — адреса не пишутся вовсе.** Если `ALATYR_PKI_PUBLIC_ADDR`
пуст или задан внутренним именем, набор не подставляет имя службы, а
очищает `config/urls` и предупреждает в журнале `vault-init`. Сертификат без
AIA/CRL проверяется сразу, но отзыв по CRL клиентам тогда недоступен. Если
достижимого адреса у внешнего Vault нет, сделайте так же:

```bash
vault write <mount>/config/urls issuing_certificates="" crl_distribution_points=""
```

**Смена адреса не чинит уже выданное.** Адрес зашит внутрь сертификата, поэтому
после смены `ALATYR_PKI_PUBLIC_ADDR` (и `docker compose up -d`, чтобы
`vault-init` переписал `config/urls`) или `config/urls` во внешнем Vault уже
выданные сертификаты нужно **перевыпустить**: отозвать и одобрить новую
заявку в админке или дождаться продления агентом.

Проверить, куда смотрит сертификат:

```bash
openssl x509 -in <сертификат>.pem -noout -text | grep -A1 'Authority Information\|CRL Distribution'
#   CA Issuers - URI:http://alatyr.corp.example:8200/v1/pki_user_mtls/ca
#   URI:http://alatyr.corp.example:8200/v1/pki_user_mtls/crl
```

Внутреннее имя (`vault:8200`, `localhost`) в выводе — причина задержки на
macOS и отказа проверки отзыва на Windows.

**OCSP.** У Vault PKI есть ответчик OCSP — `<адрес Vault>/v1/<mount>/ocsp`.
Alatyr в OCSP не участвует и адрес OCSP в сертификаты не пишет. Нужен OCSP
вашему RADIUS-серверу или другой проверяющей стороне — укажите ей адрес ответчика
Vault в её настройках. Служба `pki-public` встроенного Vault
пропускает только сертификаты УЦ и списки отзыва, OCSP через неё недоступен.

## Вход через Keycloak

Вход в админку через ваш Keycloak включается накладкой
`docker-compose.keycloak.yml` и переменными `ALATYR_KEYCLOAK_*` в `.env`;
файлы набора не правятся. Встроенный Keycloak
(`docker-compose.keycloak-builtin.yml`) — только для ознакомления: он
требует встроенного Vault и HTTPS набора. Что завести в Keycloak и как
проверить вход — `KEYCLOAK.md` в архиве набора и
[Установка → Вариант 1](installation.md#вариант-1--docker-compose).

## Сменить выбор на работающей установке

Строка `COMPOSE_PROFILES` выбирает, какие службы поднимать, и **данных не
переносит**:

- переход со встроенной базы на внешнюю — `pg_dump` из службы `postgres` и
  восстановление во внешнюю базу **до** смены строки;
- переход со встроенного Vault на внешний означает новый корень PKI: выданные
  сертификаты остаются проверяемыми, только пока жив прежний корень, и
  устройствам нужен перевыпуск;
- тома встроенных служб (`postgres_data`, `vault_data`) после смены строки не
  удаляются — только явно, `docker volume rm`.

С внешними базой и Vault `docker compose down -v` удаляет только тома набора
(учётки служб, сертификат админки); данные во внешних PostgreSQL и Vault
он не трогает.

<a id="обновление-с-выпуска-до-160"></a>

## Строка `COMPOSE_PROFILES` при обновлении

Если в `.env` установки строки `COMPOSE_PROFILES` нет, `./first-up.sh`
дописывает её сам сценарием `./migrate-env.sh` — с тем составом служб, что
поднимался в этой установке. Что дописано, сценарий печатает; прежний `.env` остаётся
рядом как `.env.before-migrate`. Порядок обновления целиком —
[Эксплуатация → Обновление](operations.md#обновление-сервера-на-новую-версию)
и `UPGRADE.md` в архиве нового выпуска.

## Kubernetes (Helm)

В Helm-чарте выбор тот же по смыслу: база — значение `postgres.mode`
(`external` — внешняя база, строка подключения в Secret; `embedded` — под в
релизе), Vault и провайдер входа — всегда внешние (`vault.addr`,
`keycloak.url`). Корни ваших УЦ (TLS базы, TLS Vault) кладутся в ConfigMap,
имя которого задаётся в `trust.existingConfigMap`: он монтируется в под
сервера только на чтение в `/etc/alatyr/trust` — тот же путь, что в наборе:

```yaml
trust:
  existingConfigMap: alatyr-trust
vault:
  caCertPath: /etc/alatyr/trust/vault-ca.pem
# database-url в Secret:
#   postgres://...?sslmode=verify-full&sslrootcert=/etc/alatyr/trust/db-ca.pem
```

`vault.caCertPath` внутри `/etc/alatyr/trust` без
`trust.existingConfigMap` — чарт роняет установку: файла в поде не будет.
Установка чарта — [Установка → Вариант 2](installation.md#вариант-2--kubernetes-helm).
