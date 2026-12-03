---
description: "Админка и API агентов на разных доменах: админка только из внутренней сети, агенты ходят на отдельное имя, в том числе снаружи. Пути, пример nginx, настройки набора, переезд агентов и проверка."
---

# Админка и API агентов на разных доменах

Типичная задача: админку открывают только из внутренней сети, а агенты
должны доставать сервер и из дома, и из командировки. Например:

- `admin.example.com` — админка, доступна только из внутренней сети;
- `api.example.com` — адрес, на который ходят агенты, доступен и из
  Интернета.

Страница описывает, как это сделать с **набором развёртывания из выпуска**
(`alatyr-deploy-<версия>.tar.gz`) и обратным прокси nginx перед ним.

## Что умеет продукт, а что делает прокси

Разделять запросы на два имени сервер Alatyr сам не умеет. У набора один
https-вход (служба `web`, порт `ALATYR_HTTPS_PORT`, по умолчанию `8443`), и
на нём отвечают и админка, и API агентов, и API администратора. Отдельного
порта или слушателя «только для агентов» нет.

Разделение делает ваш обратный прокси:

- на имени `api.example.com` он пропускает в набор **только пути агента**
  (список ниже), а на всё остальное отвечает `403`;
- на имени `admin.example.com` он пропускает всё, но только из внутренней
  сети.

Сам набор при этом не меняется: файлы compose не правятся, его https-вход
остаётся как есть и закрывается от внешней сети межсетевым экраном.

Чего этой схемой сделать нельзя (продукт этого пока не умеет):

- **Подсказка «Как подключить устройство» в админке называет адрес админки.**
  Адрес сервера в ней — это адрес, по которому открыта админка
  (`admin.example.com`), а отпечаток корня HTTPS — корень сертификата самого
  набора. Агентам этот адрес не подходит. Копируя команду установки из
  подсказки, замените адрес на `https://api.example.com` и отпечаток — на
  корень сертификата `api.example.com` (шаг 5 ниже). Строки установки агента,
  которые печатает `./first-up.sh`, тоже указывают на сам набор
  (`https://<имя>:8443`), а не на `api.example.com`.
- **Сервер не может сообщить агентам новый адрес.** Адрес сервера задаётся
  каждому агенту при установке и меняется только на самой машине: правкой
  настроек, повторной установкой пакета, политикой или MDM. Агент, который
  сейчас знает только внутренний адрес и находится вне сети, до сервера не
  дотянется и новый адрес от него не получит.
- **У агента один адрес сервера.** Запасного адреса («внутри — так, снаружи —
  так») нет. Поэтому `api.example.com` должен разрешаться и работать и
  снаружи, и изнутри сети.
- **Список путей агента держит прокси.** Если следующий выпуск добавит агенту
  новый путь, список в конфигурации прокси нужно будет дополнить. Сверяйте его
  с этой страницей при каждом обновлении.

## Схема

```mermaid
flowchart LR
    subgraph Outside["Интернет"]
        AgentOut["Агент вне офиса"]
    end
    subgraph Inside["Внутренняя сеть"]
        AgentIn["Агент в офисе"]
        AdminUser["Администратор<br/>(браузер)"]
    end
    subgraph Proxy["Обратный прокси (nginx)"]
        Api["api.example.com:443<br/>только пути агента,<br/>остальное — 403"]
        Adm["admin.example.com:443<br/>всё, только из<br/>внутренней сети"]
    end
    subgraph Set["Машина набора"]
        Web["https-вход набора<br/>:8443 (служба web)"]
        Pki["списки отзыва<br/>:8200 (служба pki-public)"]
        Srv["сервер Alatyr"]
    end
    AgentOut -->|HTTPS| Api
    AgentIn -->|HTTPS| Api
    AdminUser -->|HTTPS| Adm
    Api -->|HTTPS| Web
    Adm -->|HTTPS| Web
    Web --> Srv
    Api -. "по желанию:<br/>http://api.example.com/v1/…" .-> Pki
```

Кто куда ходит:

| Кто | Куда | Что ему нужно |
|---|---|---|
| Агент (в офисе и снаружи) | `https://api.example.com` | пути агента из списка ниже |
| Хост SSH с компонентом Keyholder, если он вне сети | `https://api.example.com` | `/api/v1/keyholder/` (по желанию, ниже) |
| Администратор | `https://admin.example.com` | всё: страницы админки и весь `/api/` |
| Браузер администратора при входе через Keycloak | ваш Keycloak | агентам Keycloak не нужен, открывать его наружу не нужно |
| Машина, проверяющая отзыв сертификата средствами ОС | адрес списков отзыва из сертификата (`ALATYR_PKI_PUBLIC_ADDR`) | по желанию, раздел [«Списки отзыва снаружи»](#списки-отзыва-снаружи-по-желанию) |

Агент ходит в сервер обычным HTTPS. Клиентского сертификата (mTLS) он
серверу не предъявляет: устройство подтверждает себя своим токеном и
подписями в заголовках запроса. Поэтому TLS можно завершать на прокси, а до
набора шифровать заново.

## Пути для `api.example.com`

Это **полный** список того, что агент выпуска 1.7.0 запрашивает у сервера.
Всё остальное на этом имени закрывайте ответом `403`.

| Путь | Метод | Зачем |
|---|---|---|
| `/api/v1/enroll` | POST | регистрация устройства |
| `/api/v1/enroll/…` (всё под этим префиксом) | GET, POST | одноразовые вызовы, аттестация (в том числе App Attest на macOS), пользовательские цели, SSH-ключи, опрос целей, списки отзыва для агента, восстановление токена, смена ключа аттестации, отчёты об указаниях на выдачу |
| `/api/v1/requests/self-reissue` | POST | перевыпуск по собственной инициативе устройства |
| `/api/v1/requests/<id>/status` | GET | состояние заявки |
| `/api/v1/requests/<id>/checkin` | POST | регулярная отметка агента |
| `/api/v1/requests/<id>/logs` | POST | журнал агента по запросу администратора (до 2 МиБ) |
| `/api/v1/requests/<id>/certificate` | GET | выданный сертификат |
| `/api/v1/requests/<id>/bundle-version` | GET | версия набора сертификатов |
| `/api/v1/requests/<id>/agent-update` | GET | предложение обновления агента |
| `/api/v1/requests/<id>/agent-update/package/…` | GET | пакет обновления агента, если он раздаётся самим сервером |
| `/api/v1/version` | GET | версия сервера |
| `/api/v1/license/attest` | POST | учёт устройства в лицензии |
| `/api/v1/keyholder/…` | GET, POST | **только если** снаружи стоят хосты SSH с компонентом Keyholder; иначе не открывайте |

Чего в списке нет намеренно, хотя имя похоже:

- `/api/v1/requests`, `/api/v1/requests.csv`, `/api/v1/requests/status-counts`,
  `/api/v1/requests/approve`, `/api/v1/requests/reject` и прочие пути под
  `/api/v1/requests/` — это API администратора (список заявок, одобрение,
  отказ). Под `/api/v1/requests/<id>/` агенту нужны только шесть окончаний из
  таблицы.
- `/api/v1/auth/…`, `/api/v1/devices/…`, `/api/v1/settings/…`,
  `/api/v1/admin/…`, `/api/v1/users/…` — вход в админку и API
  администратора.

!!! warning "Закрывайте ответом `403`, а не `404`"
    Подсказывая администратору, как починить устройство, агент проверяет, есть
    ли на сервере нужное действие: шлёт запрос без учётных данных и считает
    ответ `404` признаком «такого действия на этом сервере нет». Если прокси
    отвечает `404` на всё незнакомое, агент будет предлагать более
    разрушительный выход (например, удалить устройство), хотя мягкий есть.
    Ответ `403` такой ошибки не вызывает.

## Шаг 1. Подготовьте имена и сертификаты

1. Заведите в DNS:
    - `api.example.com` — во внешней зоне на внешний адрес прокси, во
      внутренней — на адрес прокси, доступный из офиса (агент в офисе ходит
      на то же имя);
    - `admin.example.com` — только во внутренней зоне.
2. Выпустите сертификаты на `api.example.com` и `admin.example.com` у вашего
   УЦ (корпоративного или публичного). Сертификаты отдельные: один общий
   сертификат на оба имени позволит браузеру переиспользовать соединение
   одного имени для другого.
3. Запомните, каким **корнем** выпущен сертификат `api.example.com`: его
   отпечаток понадобится агентам (шаг 5). Если корень у вас файлом:

    ```bash
    openssl x509 -in root-ca.pem -noout -fingerprint -sha256
    ```

    Агент принимает отпечаток в этом виде как есть: с двоеточиями, в любом
    регистре и с префиксом — `sha256 Fingerprint=` у OpenSSL 3,
    `SHA256 Fingerprint=` у прежних версий.

    Понадобится и отпечаток корня Alatyr — его печатает `./first-up.sh` в
    блоке «ЗАПИШИТЕ» (тот же, что ставили агентам до сих пор).

**Результат.** Изнутри сети `getent hosts api.example.com admin.example.com`
(на Windows — `Resolve-DnsName`) разрешает оба имени, снаружи — только
`api.example.com`.

## Шаг 2. Настройте прокси

Пример ниже — nginx 1.25.1 или новее на **отдельной машине** перед машиной
набора. Обозначения:

| В примере | Что подставить |
|---|---|
| `alatyr-host.example.com` | имя или адрес машины набора, как его видит прокси |
| `8443` | `ALATYR_HTTPS_PORT` набора |
| `192.0.2.10` | адрес прокси, с которого он подключается к машине набора |
| `192.168.0.0/16` | ваша внутренняя сеть, из которой открывают админку |

### Какой nginx нужен

Директива `http2 on;` из примера появилась в nginx 1.25.1. В дистрибутивах
nginx старше: в Debian 12 — 1.22, в Ubuntu 24.04 — 1.24, и с ней `nginx -t`
не проходит. Два пути:

- **Поставить nginx из репозитория nginx.org** (Debian и Ubuntu):

    ```bash
    sudo apt install curl gnupg2 ca-certificates lsb-release
    curl -fsS https://nginx.org/keys/nginx_signing.key \
      | gpg --dearmor | sudo tee /usr/share/keyrings/nginx-archive-keyring.gpg >/dev/null
    . /etc/os-release
    echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] http://nginx.org/packages/$ID $VERSION_CODENAME nginx" \
      | sudo tee /etc/apt/sources.list.d/nginx.list
    sudo apt update && sudo apt install nginx
    nginx -v
    ```

    Для RHEL и совместимых — инструкция на странице
    [nginx: Linux packages](https://nginx.org/en/linux_packages.html).

- **Оставить nginx дистрибутива (1.19.4 и новее)** и в обоих блоках
  `server` на порту 443 заменить пару строк

    ```nginx
    listen 443 ssl;
    http2 on;
    ```

    одной строкой `listen 443 ssl http2;`.

В пакете nginx дистрибутива Debian и Ubuntu включён сайт по умолчанию с
`listen 80 default_server`; вместе с блоком `default_server` из примера
`nginx -t` откажет (`duplicate default server`). Выключите его:

```bash
sudo rm -f /etc/nginx/sites-enabled/default
```

### Корень сертификата набора

Прокси подключается к https-входу набора и проверяет его сертификат. Этот
сертификат выпущен корнем `Alatyr Root CA` (режим `ALATYR_TLS=on`, по
умолчанию). Положите корень на прокси:

```bash
sudo mkdir -p /etc/nginx/alatyr
curl -fsS http://alatyr-host.example.com:8200/v1/pki/ca/pem \
  | sudo tee /etc/nginx/alatyr/alatyr-root.pem >/dev/null
openssl x509 -in /etc/nginx/alatyr/alatyr-root.pem -noout -fingerprint -sha256
```

Отпечаток должен совпасть с отпечатком корня Alatyr, который напечатал
`./first-up.sh`. Если Vault у вас свой — возьмите корень вашего PKI, если
сертификат набора ваш (`ALATYR_TLS=files`) — корень вашего УЦ.

Затем узнайте имя, на которое выпущен сертификат набора:

```bash
openssl s_client -connect alatyr-host.example.com:8443 </dev/null 2>/dev/null \
  | openssl x509 -noout -ext subjectAltName
```

Выберите из вывода любое имя вида `DNS:…` — обычно это имя машины или
`localhost`. Дальше оно обозначено `<имя из сертификата набора>`. Если в
списке одни IP-адреса, впишите имя машины в `ALATYR_TLS_NAMES`
([Своё доменное имя](installation.md#своё-доменное-имя-и-свой-сертификат)).

### Общая часть проксирования

Каталога `/etc/nginx/snippets` у nginx из nginx.org нет — создайте его:

```bash
sudo mkdir -p /etc/nginx/snippets
```

`/etc/nginx/snippets/alatyr-proxy.conf`:

```nginx
proxy_pass https://alatyr_set;
proxy_http_version 1.1;
proxy_set_header Connection "";
proxy_set_header Host $host;
# Адрес клиента ЗАМЕНЯЕТСЯ, а не дописывается: набор поверит этому заголовку
# от прокси (шаг 3), поэтому присланное клиентом пропускать нельзя.
proxy_set_header X-Forwarded-For $remote_addr;
proxy_set_header X-Forwarded-Proto https;

proxy_ssl_server_name on;
proxy_ssl_name <имя из сертификата набора>;
proxy_ssl_verify on;
proxy_ssl_verify_depth 3;
proxy_ssl_trusted_certificate /etc/nginx/alatyr/alatyr-root.pem;
proxy_ssl_protocols TLSv1.2 TLSv1.3;
```

### Два имени

`/etc/nginx/conf.d/alatyr.conf`:

```nginx
upstream alatyr_set {
    server alatyr-host.example.com:8443;
    keepalive 16;
}

# Запрос с незнакомым именем не попадает ни в админку, ни в API.
server {
    listen 443 ssl default_server;
    server_name _;
    ssl_reject_handshake on;
}
server {
    listen 80 default_server;
    server_name _;
    return 444;
}

# ── API агентов: снаружи и изнутри ──────────────────────────────────────
server {
    listen 443 ssl;
    http2 on;
    server_name api.example.com;
    server_tokens off;

    ssl_certificate     /etc/nginx/alatyr/api.example.com.fullchain.pem;
    ssl_certificate_key /etc/nginx/alatyr/api.example.com.key;
    ssl_protocols       TLSv1.2 TLSv1.3;

    # Журнал агента — до 2 МиБ.
    client_max_body_size 3m;

    location = /api/v1/enroll           { include snippets/alatyr-proxy.conf; }
    location ^~ /api/v1/enroll/         { include snippets/alatyr-proxy.conf; }
    location = /api/v1/requests/self-reissue { include snippets/alatyr-proxy.conf; }
    location ~ ^/api/v1/requests/[^/]+/(status|checkin|logs|certificate|bundle-version|agent-update)$ {
        include snippets/alatyr-proxy.conf;
    }
    location ~ ^/api/v1/requests/[^/]+/agent-update/package/ {
        include snippets/alatyr-proxy.conf;
        proxy_read_timeout 600s;
    }
    location = /api/v1/version          { include snippets/alatyr-proxy.conf; }
    location = /api/v1/license/attest   { include snippets/alatyr-proxy.conf; }

    # Только если снаружи стоят хосты SSH с компонентом Keyholder:
    # location ^~ /api/v1/keyholder/    { include snippets/alatyr-proxy.conf; }

    # Всё остальное — 403, не 404 (см. «Пути для api.example.com»).
    location / { return 403; }
}

# ── Админка: только из внутренней сети ──────────────────────────────────
server {
    listen 443 ssl;
    http2 on;
    server_name admin.example.com;
    server_tokens off;

    ssl_certificate     /etc/nginx/alatyr/admin.example.com.fullchain.pem;
    ssl_certificate_key /etc/nginx/alatyr/admin.example.com.key;
    ssl_protocols       TLSv1.2 TLSv1.3;

    # Обязательно, даже если имя есть только во внутреннем DNS: клиент
    # снаружи может прислать это имя в заголовке Host сам.
    allow 192.168.0.0/16;
    deny  all;

    # Загрузка выпуска агента в админке — архив до 2 ГиБ, потоком.
    client_max_body_size 2100m;
    proxy_request_buffering off;
    proxy_read_timeout 900s;
    proxy_send_timeout 900s;

    location / { include snippets/alatyr-proxy.conf; }
}
```

Если прокси слушает и внешний, и внутренний интерфейс, надёжнее повесить
`admin.example.com` только на внутренний: `listen <внутренний адрес
прокси>:443 ssl;`. Ограничение `allow`/`deny` оставьте и тогда.

```bash
sudo nginx -t && sudo systemctl reload nginx
```

**Результат.** `nginx -t` пишет `syntax is ok` и `test is successful`.

!!! note "Прокси на той же машине, что и набор"
    Прокси, установленный прямо на машину набора и подключающийся к
    `127.0.0.1:8443`, набор видит с адресом шлюза сети Docker. Такой адрес
    вписывать в списки доверия шага 3 нельзя (набор откажется стартовать),
    а без него все агенты для сервера окажутся одним клиентом — см.
    предупреждение в шаге 3. Ставьте прокси на отдельную машину или
    запускайте его контейнером в сети набора с закреплённым адресом
    (раздел `README.md` набора про `ALATYR_TLS_OFFLOAD_PROXIES`).

!!! note "Набор с `ALATYR_TLS=off`"
    Если TLS набора выключен и админка отдаётся по http на `ALATYR_UI_PORT`,
    в `alatyr-proxy.conf` укажите `proxy_pass http://alatyr_set;`, в
    `upstream` — порт `ALATYR_UI_PORT` и уберите строки `proxy_ssl_*`. Тогда
    шаг 3 обязателен не только для адреса клиента, но и для схемы `https`:
    без него агент считается подключённым по http и не получает обновление.

## Шаг 3. Настройте набор

В `.env` набора (каталог `alatyr-deploy-<версия>`):

```bash
# 1. Адрес админки — в список разрешённых Origin. Строку не заменяйте,
#    а допишите через запятую: first-up.sh уже вписал туда адреса машины.
ALATYR_EXTRA_ORIGINS=<прежнее значение>,https://admin.example.com

# 2. Прокси, которому набор верит адрес клиента. Адрес — как его видит
#    машина набора.
ALATYR_TLS_OFFLOAD_PROXIES=192.0.2.10

# 3. Тот же адрес — серверу, ВМЕСТЕ с адресами служб web и ui набора
#    (по умолчанию 198.18.231.10 и 198.18.231.11; если вы меняли
#    ALATYR_NET_WEB_IP и ALATYR_NET_UI_IP — их значения).
ALATYR_TRUSTED_PROXIES=198.18.231.10/32,198.18.231.11/32,192.0.2.10/32
```

Примените:

```bash
./first-up.sh
```

!!! warning "Без строк 2 и 3 все агенты снаружи — один клиент"
    Регистрация и другие вызовы агента ограничены по частоте **с одного
    адреса** (регистрация — около шести в минуту). Если набор не верит
    прокси, адрес у всех агентов, пришедших через `api.example.com`, один —
    адрес прокси, и они делят этот предел: при массовой регистрации или
    переезде агенты получают отказ `429`. Журнал сервера и аудит тоже теряют
    настоящий адрес устройства.

Без строки 1 вход в админку по `https://admin.example.com` выглядит как
«неверный пароль»: браузер присылает заголовок `Origin`, которого сервер не
знает.

**Результат.** `docker compose logs web | grep OFFLOAD` показывает строку
`[web] ALATYR_TLS_OFFLOAD_PROXIES: доверяю X-Forwarded-For … от 192.0.2.10`,
а `docker compose logs server | grep "доверенные прокси"` — список из трёх
адресов.

### Вход через Keycloak

Если в админку входят через Keycloak, допишите в клиенте Alatyr в Keycloak:

- **Valid redirect URIs** — `https://admin.example.com/auth/callback`;
- **Valid post logout redirect URIs** — `https://admin.example.com`.

Подробнее — `KEYCLOAK.md` в наборе. Агентам Keycloak не нужен: открывать его
наружу ради агентов не требуется.

## Шаг 4. Закройте всё лишнее межсетевым экраном

Https-вход набора отвечает **на всё**: и админку, и API администратора. Если
он доступен снаружи напрямую, вся схема с прокси теряет смысл.

| Порт машины набора | Откуда разрешить |
|---|---|
| `ALATYR_HTTPS_PORT` (`8443`) | с прокси (`192.0.2.10`) и, на время переезда агентов, из внутренней сети |
| `ALATYR_UI_PORT` (`3000`) | ниоткуда, кроме самой машины |
| `ALATYR_API_PORT` (`8090`) | ниоткуда: по умолчанию он и так слушает только `127.0.0.1` — не меняйте `ALATYR_API_BIND` |
| `ALATYR_PKI_PORT` (`8200`, списки отзыва) | из сети агентов; наружу — только если нужны [списки отзыва снаружи](#списки-отзыва-снаружи-по-желанию), и лучше через прокси |
| Vault, PostgreSQL | ниоткуда снаружи набора (набор их наружу и не публикует) |

!!! danger "Правила ufw, firewalld и цепочки INPUT эти порты не закрывают"
    Порты `8443` и `3000` публикует Docker: подключение к ним он
    перенаправляет в контейнер ещё до цепочки INPUT, поэтому правило
    `deny 8443` в ufw, firewalld или в цепочке `input` nftables на них не
    действует — снаружи `8443` продолжает отвечать. Закрывать их нужно в
    цепочке `DOCKER-USER`, которую Docker для этого и оставляет, либо
    межсетевым экраном вне машины набора.

Ниже — правила для `DOCKER-USER` (Docker с iptables, как по умолчанию).
Сопоставлять нужно по **исходному** порту назначения (`--ctorigdstport`):
после перенаправления в контейнер порт у пакета другой. Набор слушает и
IPv6, поэтому те же правила ставятся и в `ip6tables`.

Сохраните сценарий `/usr/local/sbin/alatyr-docker-user.sh`, подставив свои
значения в первых строках:

```sh
#!/bin/sh
# Закрывает порты набора снаружи. Повторный запуск безопасен.
set -eu
IF=eth0                      # интерфейс, на который приходят внешние подключения
PROXY4=192.0.2.10            # адрес прокси
INTERNAL4=192.168.0.0/16     # внутренняя сеть — только на время переезда агентов; потом строку с ним удалить
HTTPS_PORT=8443              # ALATYR_HTTPS_PORT
UI_PORT=3000                 # ALATYR_UI_PORT

for T in iptables ip6tables; do
    $T -N ALATYR-PORTS 2>/dev/null || true
    $T -F ALATYR-PORTS
    $T -C DOCKER-USER -i "$IF" -j ALATYR-PORTS 2>/dev/null \
        || $T -I DOCKER-USER -i "$IF" -j ALATYR-PORTS
done

# Разрешено: прокси и (на время переезда) внутренняя сеть — только к https-входу.
iptables -A ALATYR-PORTS -s "$PROXY4" -p tcp -m conntrack --ctorigdstport "$HTTPS_PORT" --ctdir ORIGINAL -j RETURN
iptables -A ALATYR-PORTS -s "$INTERNAL4" -p tcp -m conntrack --ctorigdstport "$HTTPS_PORT" --ctdir ORIGINAL -j RETURN

# Остальным — закрыто, по IPv4 и по IPv6.
for T in iptables ip6tables; do
    for P in "$HTTPS_PORT" "$UI_PORT"; do
        $T -A ALATYR-PORTS -p tcp -m conntrack --ctorigdstport "$P" --ctdir ORIGINAL -j DROP
    done
done
```

Если прокси или внутренняя сеть ходят к машине набора и по IPv6, добавьте
для них такие же строки `ip6tables … -j RETURN` перед закрывающими.

Чтобы правила переживали перезагрузку и перезапуск Docker, запускайте
сценарий службой systemd после Docker —
`/etc/systemd/system/alatyr-docker-user.service`:

```ini
[Unit]
Description=Alatyr: закрыть порты набора снаружи
After=docker.service
PartOf=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/alatyr-docker-user.sh

[Install]
WantedBy=multi-user.target docker.service
```

```bash
sudo chmod 755 /usr/local/sbin/alatyr-docker-user.sh
sudo systemctl daemon-reload
sudo systemctl enable --now alatyr-docker-user.service
sudo iptables -S ALATYR-PORTS && sudo ip6tables -S ALATYR-PORTS
```

Сохранять правила через `iptables-save` или `netfilter-persistent` не нужно:
вместе с вашими они сохранят и цепочки Docker, а Docker заводит их сам при
каждом запуске. Когда переезд агентов закончен, удалите строку с
`INTERNAL4` и выполните `sudo systemctl restart alatyr-docker-user.service`.

Если Docker настроен на межсетевой экран nftables (`"firewall-backend":
"nftables"` в `/etc/docker/daemon.json`), цепочки `DOCKER-USER` нет —
закрывайте порты межсетевым экраном вне машины набора.

**Результат.** С машины вне сети `curl -m 5 -k https://<внешний адрес машины
набора>:8443/` не подключается (тайм-аут), по IPv6 — так же; с прокси
`curl -k https://alatyr-host.example.com:8443/api/v1/version` отвечает
версией.

## Шаг 5. Подключите агентов к новому адресу

### Новые устройства

Ставьте агента с адресом `https://api.example.com` и отпечатком
`ALATYR_SERVER_CA_FINGERPRINT`, в котором через запятую два корня: корень
сертификата `api.example.com` (шаг 1) и корень Alatyr. Порт `443` писать не
нужно. Пример для Linux:

```bash
sudo apt install network-manager      # агент Linux ставит сертификат через NetworkManager
sudo ALATYR_SERVER="https://api.example.com" \
     ALATYR_SERVER_CA_FINGERPRINT="<корень сертификата api.example.com>,<корень Alatyr>" \
     ALATYR_CORP_DOMAIN="example.com" \
     ALATYR_DEVICE_USER="<пользователь машины>" \
     apt install ./alatyr-agent_<версия>_amd64.deb
```

`ALATYR_DEVICE_USER` нужен, когда пакет ставят не из консольного сеанса
сотрудника (по SSH, скриптом): без него пользовательская половина агента
остаётся выключенной — [Установка → Linux](installation.md#linux), абзац
«Владелец машины».

Зачем второй корень. Соединение агента идёт через прокси, и его проверяет
первый корень. Сервер же сообщает агенту корень своего собственного
https-входа — корень Alatyr. Если его нет в списке, агент на каждом такте
пишет в журнал предупреждение «сервер объявил корень TLS, которого нет в
явном якоре … Допишите отпечаток в ALATYR_SERVER_CA_FINGERPRINT» с корнем
Alatyr в поле `missing`. Работе оно не мешает, но второй корень в списке
его убирает и ничего не ослабляет: сертификаты под корнем Alatyr выпускает
только сам набор и только на свои имена.

Остальные системы и параметры — [Установка → Агент](installation.md#агент):
везде вместо адреса набора подставляйте `https://api.example.com`.

Подсказка «Как подключить устройство» в админке, открытой по
`admin.example.com`, покажет адрес `https://admin.example.com` и отпечаток
корня сертификата набора — замените оба значения в скопированной команде.

### Уже установленные агенты: переезд адреса

Адрес сервера хранится на каждой машине, и сменить его можно только там.
Сделайте это, **пока машины видят прежний адрес** — то есть пока они в
офисе или в VPN, либо средствами MDM, которые доставляют настройки через
Интернет.

1. **Оставьте прежний адрес работающим** на всё время переезда: https-вход
   набора из внутренней сети (шаг 4) не закрывайте, пока все устройства не
   перешли.
2. **Поменяйте на машинах два значения за один раз:**
    - `ALATYR_SERVER` — на `https://api.example.com`;
    - отпечаток корня — **допишите** через запятую корень сертификата
      `api.example.com` к уже заданному значению, в тот же ключ, которым
      агент поставлен: `ALATYR_SERVER_CA_FINGERPRINT` или, у агентов,
      поставленных по прежней инструкции, устаревший `ALATYR_CA_FINGERPRINT`
      ([какой ключ за что отвечает](installation.md#ca-fingerprint)). Прежний
      отпечаток (корень Alatyr) не убирайте.

    Как это сделать на каждой системе — там же, где описана смена адреса
    при установке: [Linux](installation.md#linux) (шаг 2, правка
    `config.env`), [macOS](installation.md#сменить-адрес-сервера-после-установки),
    [Windows](installation.md#windows) (команда обновления или ремонта с
    ключами `ALATYR_SERVER` и отпечатка, из командной строки администратора).
    На Windows значение из групповой политики не перебивает ключ, переданный
    при установке, — таким машинам адрес меняют командой установки
    ([Раскатка на парк](installation.md#раскатка-на-парк)).

    Если при установке отпечаток не задавали вовсе, агент закрепит корень
    нового адреса сам, при первом обращении к нему.

3. **Дождитесь следующего такта агента** — до 10 минут. После перезапуска
   службы агента (команды — на тех же страницах) первое обращение к серверу
   тоже не мгновенное: служба выжидает случайную паузу до двух минут, и всё
   это время в журнале агента может не быть ни одной новой строки.

Что происходит с устройством при смене адреса:

- регистрация, выданные сертификаты и одобрения **сохраняются** — сервер
  тот же, и устройство он узнаёт по своему токену;
- корни целей агент для нового адреса закрепляет заново, при первом
  обращении: сервер тот же и присылает те же корни, поэтому действий не
  требуется;
- если отпечаток корня `api.example.com` не дописан, а при установке
  отпечаток задан, агент к новому адресу **не подключится**: в его журнале
  будет отказ проверки сертификата сервера. Допишите отпечаток — адрес
  менять обратно не нужно.

**Результат.** В админке, в разделе **Устройства**, у этого устройства
«Последняя активность» показывает время **после** смены настроек. Это и есть
доказательство, что агент работает через новый адрес.

Строка `Server:     https://api.example.com (источник: …)` в выводе
`alatyr-agent status` (Linux: `sudo /usr/local/bin/alatyr-agent status`,
macOS: `/Applications/alatyr-agent.app/Contents/MacOS/alatyr-agent status`,
Windows: `& "C:\Program Files\AlatyrAgent\alatyr-agent.exe" status` из
PowerShell администратора) подтверждает только, что настройка применилась:
она показывает новый адрес сразу после правки, **даже если подключиться к
нему агент не может**. Не обновляется «Последняя активность» — ищите в
журнале агента отказ `корень сертификата сервера не входит в закреплённые`:
он означает, что не дописан отпечаток корня `api.example.com`.

Когда «Последняя активность» обновилась у всех устройств уже после смены
настроек, закройте https-вход набора из внутренней сети, оставив доступ
только с прокси.

## Списки отзыва снаружи (по желанию)

Адрес списков отзыва (CRL) и сертификата УЦ записывается **внутрь каждого
выданного сертификата** — это `ALATYR_PKI_PUBLIC_ADDR`, по умолчанию
`http://<адрес машины набора>:8200`. Агенту он не нужен: списки отзыва агент
получает у сервера через `/api/v1/enroll/…`. Нужен он тем, кто проверяет
отзыв средствами ОС по адресу из сертификата.

Если такая проверка должна работать и вне сети, опубликуйте эти пути через
прокси по http — сам `pki-public` отдаёт только списки отзыва и сертификаты
УЦ, остальное отвергает:

```nginx
server {
    listen 80;
    server_name api.example.com;
    server_tokens off;

    location ~ "^/v1/(pki|pki_wifi|pki_user_mtls|pki_vpn|pki_k8s|pki_web)/(ca|crl|ca/pem|crl/pem|ca_chain)$" {
        limit_except GET { deny all; }
        proxy_pass http://alatyr-host.example.com:8200;
    }
    location / { return 403; }
}
```

И впишите в `.env` набора `ALATYR_PKI_PUBLIC_ADDR=http://api.example.com`,
затем `./first-up.sh`. Если он откажет со строкой «нужна настройка с
корневым токеном» — выполните `./vault-root-once.sh setup` и снова
`./first-up.sh`.

Новый адрес попадает только в сертификаты, выпущенные **после** смены. В уже
выданных остаётся прежний; они получат новый при продлении или перевыпуске.
Работает это только со встроенным Vault набора (служба `pki-public`); свой
Vault публикует списки отзыва сам, по своему адресу.

## Проверка

Выполняйте по порядку. Всё, что «снаружи», — с машины вне вашей сети.
Команды `curl` в пунктах 1–4 проверяют сертификат `api.example.com`: если он
выпущен корпоративным УЦ, корень которого не установлен в системное
хранилище этой машины, добавьте к ним `--cacert root-ca.pem` (файл корня из
шага 1).

1. **API доступен снаружи.**

    ```bash
    curl -sS https://api.example.com/api/v1/version
    ```

    Ответ — JSON с версией сервера, той же, что в релизных заметках.

2. **Пути агента открыты.**

    ```bash
    curl -s -o /dev/null -w '%{http_code}\n' -X POST \
      -H 'Content-Type: application/json' -d '{}' \
      https://api.example.com/api/v1/enroll/nonce
    ```

    Любой код, **кроме** `403` и `404` (обычно `400` или `429`): запрос дошёл
    до сервера.

3. **Остальное на `api.example.com` закрыто.**

    ```bash
    for p in / /api/v1/auth/config /api/v1/requests /api/v1/devices /api/v1/settings/system; do
      printf '%s ' "$p"; curl -s -o /dev/null -w '%{http_code}\n' "https://api.example.com$p"
    done
    ```

    На каждый путь — `403`.

4. **Админка снаружи недоступна, даже если знать имя.**

    ```bash
    curl -s -o /dev/null -w '%{http_code}\n' \
      --resolve admin.example.com:443:<внешний адрес прокси> \
      https://admin.example.com/
    ```

    Ответ `403` (сработал `deny all`) или ошибка соединения.

5. **Https-вход набора снаружи напрямую недоступен** — проверка из шага 4.

6. **Сервер видит настоящий адрес клиента.** На машине набора, сразу после
   пункта 1:

    ```bash
    docker compose logs --since 10m server | grep '/api/v1/version' \
      | grep -v -e '"client_ip":"::1"' -e '"client_ip":"127.0.0.1"' | tail -3
    ```

    Фильтр нужен: проверка здоровья набора запрашивает тот же путь каждые
    5 секунд изнутри контейнера, с адресом `::1`. В оставшихся строках поле
    `client_ip` — адрес машины, с которой вы выполнили пункт 1, а не
    `192.0.2.10` и не `198.18.231.x`.

7. **Админка работает изнутри.** Откройте `https://admin.example.com` в
   браузере из внутренней сети и войдите. Браузер не предупреждает о
   сертификате, вход проходит. «Неверный пароль» при верном пароле — адреса
   `https://admin.example.com` нет в `ALATYR_EXTRA_ORIGINS` (шаг 3).

8. **Новый агент снаружи получает сертификат.** На машине вне сети
   поставьте агента с `ALATYR_SERVER=https://api.example.com` (шаг 5).
   Устройство появляется в админке в разделе **Устройства**; после одобрения
   агент ставит сертификат, и `alatyr-agent status` показывает его
   установленным.

9. **Переехавший агент на связи.** На машине, где адрес сменили (шаг 5),
   «Последняя активность» устройства в админке показывает время после смены.
   Строки `Server:` в `alatyr-agent status` для этого мало (шаг 5,
   «Результат»).

## Что нельзя открывать наружу

- **Https-вход набора** (`ALATYR_HTTPS_PORT`, `8443`) напрямую: на нём
  админка и весь API администратора. Снаружи — только через прокси со
  списком путей.
- **Имя `admin.example.com`** и любые пути, кроме перечисленных в
  [таблице путей](#пути-для-apiexamplecom). В том числе `/api/v1/auth/…`
  (вход в админку), `/api/v1/devices/…`, `/api/v1/settings/…`,
  `/api/v1/admin/…`, `/api/v1/users/…` и список заявок `/api/v1/requests`.
- **`/api/v1/keyholder/…`** — если снаружи нет хостов SSH с компонентом
  Keyholder.
- **Порты `ALATYR_UI_PORT` (`3000`) и `ALATYR_API_PORT` (`8090`)**, Vault,
  PostgreSQL, Keycloak.
- **`ALATYR_TLS_OFFLOAD_PROXIES` и `ALATYR_TRUSTED_PROXIES` шире адреса
  прокси.** Каждый адрес в этих списках сам называет серверу адрес клиента;
  лишняя запись позволяет подделать адрес и обойти ограничения по частоте и
  список разрешённых адресов Keyholder.

## См. также

- [Установка → Свой обратный прокси](installation.md#свой-обратный-прокси)
- [Установка → Агент](installation.md#агент) — адрес сервера и отпечаток корня
- [Конфигурация](configuration.md)
