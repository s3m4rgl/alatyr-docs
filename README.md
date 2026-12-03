# Alatyr

**Alatyr** — автоматизация сертификатов для корпоративного парка: выпускает и
продлевает клиентские сертификаты, держит закрытые ключи в железе устройства
(TPM, Secure Enclave, смарт-карта) и доводит готовый сертификат до потребителя —
Wi-Fi и проводного 802.1X, входа по смарт-карте, mTLS, SSH и доступа к
Kubernetes.

Этот репозиторий — документация и материалы для развёртывания:

- **Документация** — опубликована как сайт:
  **https://docs.alatyr.vnd-tech.ru/**
- **Выпуски** — набор развёртывания сервера и пакеты агента:
  [Releases](https://github.com/s3m4rgl/alatyr-docs/releases)

## С чего начать

| Задача | Куда идти |
| --- | --- |
| Понять, что продукт делает и кому нужен | [Обзор](docs/index.md), [Сценарии применения](docs/use-cases.md) |
| Поднять пилот | [Быстрый старт](docs/quickstart.md), [Пилот](docs/pilot.md) |
| Разобраться в устройстве и доверии | [Архитектура и PKI](docs/architecture.md) |
| Прикинуть железо под парк | [Расчёт ресурсов](docs/sizing.md) |
| Развернуть сервер и поставить агентов | [Установка](docs/installation.md) |
| Настроить роли, цели и издателей | [Конфигурация](docs/configuration.md), [Администрирование](docs/administration.md) |
| Понять пределы применимости | [Известные ограничения](docs/limitations.md) |

## Состав продукта

| Компонент | Назначение |
| --- | --- |
| Сервер Alatyr | Приём заявок, проверка аттестации устройства, выпуск через PKI, журнал аудита, REST API |
| Админка | Очередь заявок, устройства, сертификаты, роли, настройки политик |
| PostgreSQL | Устройства, заявки, сертификаты, журнал аудита, лицензионный учёт |
| Vault | PKI: корневой и промежуточный УЦ, выпуск и отзыв; отдельный движок для SSH |
| Агент Alatyr | Заводит ключ в железе устройства, формирует заявку, ставит выданный сертификат и профиль сети |

Сервер и админка поставляются готовыми образами
[`s3m4rgl/alatyr-server`](https://hub.docker.com/r/s3m4rgl/alatyr-server) и
[`s3m4rgl/alatyr-frontend`](https://hub.docker.com/r/s3m4rgl/alatyr-frontend).
Тег образов совпадает с номером выпуска (`1.7.0`) и задаётся явно: тега
`latest` нет, чтобы установка не сменила версию сама.

## Быстрый старт

### Docker Compose — набор развёртывания

Скачайте `alatyr-deploy-1.7.0.tar.gz` со страницы
[выпуска](https://github.com/s3m4rgl/alatyr-docs/releases/latest):

```bash
tar -xzf alatyr-deploy-1.7.0.tar.gz
cd alatyr-deploy-1.7.0
./first-up.sh
```

Набор поднимает PostgreSQL, встроенный Vault с корневым и промежуточными УЦ,
сервер Alatyr и админку; `first-up.sh` придумывает секреты и печатает адрес
админки и учётные данные администратора. Тег образов в наборе уже вписан.
Ваши PostgreSQL, Vault или Keycloak подключаются строкой `COMPOSE_PROFILES`
в `.env` — [Встроенное или внешнее](docs/dependencies.md). По шагам —
[Быстрый старт](docs/quickstart.md).

### Kubernetes — Helm-чарт

```bash
helm upgrade --install alatyr charts/alatyr \
  --namespace alatyr --create-namespace \
  --set image.server=s3m4rgl/alatyr-server \
  --set image.frontend=s3m4rgl/alatyr-frontend \
  --set image.tag=1.7.0 \
  --values my-values.yaml
```

Чарт разворачивает сервер, админку и (по желанию) PostgreSQL; Vault
подключается как внешний. Обязательные значения перечислены в
[`charts/alatyr/values.yaml`](charts/alatyr/values.yaml), без них установка
останавливается с понятным сообщением. Порядок —
[Установка → Kubernetes](docs/installation.md#вариант-2--kubernetes-helm).

## Состав репозитория

| Путь | Назначение |
| --- | --- |
| [`docs/`](docs/) | Исходники документации (MkDocs Material) |
| [`charts/alatyr/`](charts/alatyr/) | Helm-чарт для Kubernetes |
| [`docker-compose.selfhosted.yml`](docker-compose.selfhosted.yml), [`vault-bootstrap.sh`](vault-bootstrap.sh), [`vault-selfhosted.hcl`](vault-selfhosted.hcl) | Прежний состав со встроенным УЦ — только для уже развёрнутых на нём установок, [разбор](docs/selfhosted-ca.md). Новым установкам — набор развёртывания из выпуска |
| [`mkdocs.yml`](mkdocs.yml) | Навигация и оформление сайта |

## Сборка документации локально

```bash
pip install -r requirements.txt
mkdocs serve
```

Сайт поднимется на `http://127.0.0.1:8000` и будет перечитывать изменения на лету.

## Обратная связь

Неточность в документации, нехватка раздела, расхождение с поведением
продукта — заводите issue в этом репозитории и указывайте версию, на которой
наблюдали расхождение.
