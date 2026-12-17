# Sangel Microservices

[![Deploy backend](https://github.com/moskaletsd/sangel-microservices/actions/workflows/deploy.yml/badge.svg?branch=main)](https://github.com/moskaletsd/sangel-microservices/actions/workflows/deploy.yml)

Бэкенд маркетплейса охранных услуг. Клиенты могут искать услуги, создавать заявки, сохранять избранное и оставлять отзывы. Компании управляют каталогом и заявками, а администраторы просматривают данные и отчёты через API.

## Архитектура

Сервисы написаны на TypeScript и работают на Node.js 22 с Express. API Gateway принимает HTTP-запросы и направляет их в соответствующие сервисы. Они обмениваются событиями через RabbitMQ. Пользователи, каталог и заявки хранятся в отдельных базах PostgreSQL.

| Компонент | Назначение |
| --- | --- |
| [`api-gateway`](api-gateway/) | Маршрутизация API, ограничение частоты запросов и Swagger UI |
| [`user-service`](user-service/) | Регистрация, вход, профили пользователей и токены JWT |
| [`company-service`](company-service/) | Компании, категории, услуги и скидки |
| [`order-service`](order-service/) | Заявки, отзывы и избранное |
| [`analytics-service`](analytics-service/) | Административные маршруты и отчёты |
| [`shared/event-bus`](shared/event-bus/) | Общие типы событий, публикация и обработка сообщений RabbitMQ |

## Локальный запуск

Нужны Docker и Docker Compose. Из корня репозитория выполните:

```bash
docker compose up --build -d --wait
curl -fsS http://localhost:3000/health
```

| Адрес | Назначение |
| --- | --- |
| [localhost:3000/api-docs/](http://localhost:3000/api-docs/) | Swagger UI |
| [localhost:3000/health](http://localhost:3000/health) | Проверка состояния API Gateway |
| [localhost:3000/api/v1/categories](http://localhost:3000/api/v1/categories) | Пример публичного запроса к каталогу |
| [localhost:15672](http://localhost:15672/) | Панель RabbitMQ (`guest` / `guest`) |

Полный контракт API описан в [спецификации OpenAPI](api-gateway/openapi.yaml). Для защищённых запросов получите `data.tokens.access_token` через `POST /api/v1/auth/login` и передайте его через **Authorize** в Swagger UI.

Docker Compose использует локальные значения по умолчанию. Чтобы задать собственные ключи JWT, создайте `.env` в корне и укажите разные значения `JWT_ACCESS_SECRET` и `JWT_REFRESH_SECRET`.

Для заполнения локального стенда тестовыми данными нужен Node.js 22+. Скрипт выведет данные для входа.

```bash
node scripts/seed.mjs
```

Остановить контейнеры с сохранением данных можно командой `docker compose down`.

## Развёртывание на VPS

Поддерживаются Ubuntu 24.04 LTS и 26.04 LTS. Нужен SSH-доступ с `sudo`. Разрешите входящие подключения к TCP-портам 22 для SSH и 80 для HTTP. Для HTTPS откройте также 443.

На сервере с 2 ГБ RAM добавьте swap перед первой сборкой. `COMPOSE_PARALLEL_LIMIT=1` ограничивает число параллельных сборок.

### Первый запуск

Выполните на VPS:

```bash
sudo apt-get update && sudo apt-get install -y git
git clone https://github.com/moskaletsd/sangel-microservices.git
cd sangel-microservices
sudo ./scripts/setup-server.sh
sudo env COMPOSE_PARALLEL_LIMIT=1 ./scripts/deploy.sh
```

Установщик настраивает Docker Engine, Docker Compose и nginx. Скрипт развёртывания применяет [серверную конфигурацию Compose](docker-compose.prod.yml), создаёт секреты в `/etc/sangel/production.env` при первом запуске и ждёт готовности контейнеров.

nginx проксирует запросы к API Gateway на `127.0.0.1:3000` и перенаправляет `/` на `/api-docs/`. Микросервисы, PostgreSQL и RabbitMQ доступны внутри сети Docker. Проверьте с другого компьютера:

```bash
curl -fsS http://SERVER_IP/health
curl -fsS http://SERVER_IP/api/v1/categories
```

### Подготовка сервера через Ansible

[Плейбук `provision.yml`](ansible/provision.yml) устанавливает системные пакеты, настраивает репозиторий Docker и каталог окружения `/etc/sangel`, включает и запускает Docker и nginx. [Плейбук `site.yml`](ansible/site.yml) включает эти шаги и проверяет API Gateway через nginx. При недоступном API он запускает развёртывание. Для обновлений кода на рабочем VPS используется GitHub Actions.

На машине, с которой вы подключаетесь к VPS, установите Ansible. На macOS можно использовать `brew install ansible`. Скопируйте пример и укажите IPv4 сервера в `ansible/inventory.ini`.

```bash
cp ansible/inventory.ini.example ansible/inventory.ini
ansible -i ansible/inventory.ini backend -m ansible.builtin.ping --ask-pass
ansible-playbook -i ansible/inventory.ini ansible/site.yml --check --diff --ask-pass
ansible-playbook -i ansible/inventory.ini ansible/site.yml --ask-pass
```

Используйте обычный SSH-доступ администратора. При входе по ключу уберите `--ask-pass`. Повторный запуск на настроенном сервере при актуальном кэше пакетов должен завершиться с `changed=0` и `failed=0`. Для стенда с перенаправлением на HTTPS укажите `-e sangel_health_url=https://api.example.com/health` с фактическим доменом.

### Автодеплой через GitHub Actions

[Workflow `Deploy backend`](.github/workflows/deploy.yml) запускается при каждом `push` в `main`. Он подключается к VPS по SSH, обновляет код до `origin/main`, собирает образы и проверяет готовность контейнеров. В **Actions → Deploy backend** можно также запустить workflow вручную для `main`.

<details>
<summary>Подключение нового VPS к GitHub Actions</summary>

Выполните настройку перед первым запуском workflow. На компьютере с административным SSH-доступом задайте IPv4 VPS и создайте отдельный ключ:

```bash
VPS_IP=SERVER_IP
ssh-keygen -t ed25519 -N '' -C sangel-github-actions -f ~/.ssh/sangel-actions
```

Установите команду автодеплоя и добавьте публичный ключ. При необходимости подставьте фактический путь к серверной копии репозитория вместо `/root/sangel-microservices`.

```bash
scp -p scripts/deploy-from-github.sh "root@$VPS_IP:/usr/local/sbin/sangel-deploy-from-github" &&
deploy_pubkey=$(cat ~/.ssh/sangel-actions.pub) &&
printf 'restrict,command="/usr/local/sbin/sangel-deploy-from-github /root/sangel-microservices" %s\n' "$deploy_pubkey" | \
  ssh -T "root@$VPS_IP" \
    'umask 077 && mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys'
```

Получите публичный ключ сервера через административное SSH-подключение:

```bash
host_key=$(ssh "root@$VPS_IP" 'cut -d " " -f 1,2 /etc/ssh/ssh_host_ed25519_key.pub') &&
printf '%s %s\n' "$VPS_IP" "$host_key"
```

Откройте **Settings → Secrets and variables → Actions** в репозитории и добавьте значения в соответствующие вкладки:

| Вкладка | Имя | Значение |
| --- | --- | --- |
| Variables | `DEPLOY_HOST` | Публичный IPv4 VPS |
| Variables | `DEPLOY_KNOWN_HOSTS` | Строка из предыдущей команды целиком |
| Secrets | `DEPLOY_SSH_KEY` | Содержимое `~/.ssh/sangel-actions` с первой и последней строками |

Разрешите входящие SSH-подключения с GitHub Actions. Отправьте изменения в `main` и проверьте, что в журнале workflow появилась строка `Deployed commit` с хешем, а `/health` возвращает `status: ok`.

</details>

### HTTPS

Для входа и передачи токенов используйте HTTPS. Направьте DNS-запись `A` домена на публичный IPv4 VPS. Откройте TCP-порты 80 и 443. В `/etc/nginx/sites-available/sangel` замените `server_name _;` на `server_name api.example.com;` со своим доменом. Затем выпустите сертификат:

```bash
sudo nginx -t && sudo systemctl reload nginx
sudo apt-get install -y certbot python3-certbot-nginx
sudo certbot --nginx --redirect -d api.example.com
curl -fsS https://api.example.com/health
```

### Обновление и диагностика

Для ручного обновления запустите в каталоге проекта на VPS:

```bash
git pull --ff-only
sudo env COMPOSE_PARALLEL_LIMIT=1 ./scripts/deploy.sh
```

Повторное развёртывание использует существующие тома, секреты и конфигурацию nginx. TypeORM синхронизирует схему при запуске. Перед обновлениями, которые меняют схему, сохраните копии баз и `/etc/sangel/production.env`.

```bash
sudo ./scripts/compose-prod.sh ps
sudo ./scripts/compose-prod.sh logs --tail=100
sudo journalctl -u nginx -n 50
```

## Ошибки приложения в Sentry Cloud

Создайте проект **Node.js** в Sentry Cloud. Скопируйте DSN проекта из **Settings → Projects → Client Keys (DSN)** и добавьте его в `/etc/sangel/production.env` на VPS:

```dotenv
SENTRY_DSN=https://PUBLIC_KEY@HOST/PROJECT_ID
```

Автодеплой читает этот файл при запуске контейнеров. Пять сервисов отправляют ошибки с тегом `service`, именем окружения и стеком вызовов. Исходный текст исключений остаётся в логах сервиса. При пустом `SENTRY_DSN` отправка отключена.

После развёртывания выполните на VPS из каталога проекта команду ниже. Она отправляет тестовое исключение из контейнера API Gateway:

```bash
sudo ./scripts/compose-prod.sh exec -T api-gateway node -e '
const reporting = require("@sangel/error-reporting");
reporting.initErrorReporting("api-gateway");
const error = new Error();
error.name = "SangelSentryTest";
const id = reporting.reportError(error);
if (!id) throw new Error("Check SENTRY_DSN");
reporting.flushErrorReporting(5000).then(sent => {
  if (!sent) throw new Error("Sentry transport timed out");
  console.log("Event ID:", id);
});
'
```

В **Issues** проекта Sentry найдите `SangelSentryTest` или выполните поиск по ID события. У события должен быть тег `service:api-gateway`.
