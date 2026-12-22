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

## Развёртывание в Kubernetes

В [инструкции ЛР7](deploy/k8s/README.md) описано развёртывание в kind и в Yandex Managed Kubernetes. Манифесты используют те же образы пяти сервисов. Перед запуском приложений отдельные Kubernetes Job подготавливают базы.

## Мониторинг на VPS

Дашборд **Sangel Monitoring** показывает загрузку CPU, использование памяти и корневого диска, входящий и исходящий сетевой трафик. В нём также видны статусы `/health` всех пяти сервисов и логи контейнеров Docker с фильтром по имени контейнера.

На Linux VPS сначала запустите основной стек. Затем выполните из каталога проекта:

```bash
sudo ./scripts/compose-monitoring.sh up -d --wait
sudo ./scripts/compose-monitoring.sh ps
```

Мониторинг работает отдельным проектом Compose. При первом запуске пароль Grafana создаётся в `/etc/sangel/monitoring.env`. Чтобы посмотреть пароль на VPS, выполните `sudo sed -n 's/^SANGEL_GRAFANA_PASSWORD=//p' /etc/sangel/monitoring.env`.

На своём компьютере откройте SSH-туннель и оставьте его запущенным:

```bash
ssh -N -L 3001:127.0.0.1:3001 root@SERVER_IP
```

Войдите на [дашборд Grafana](http://127.0.0.1:3001/d/sangel-observability/sangel-monitoring) под пользователем `admin`. Первые графики заполняются после нескольких опросов с интервалом 30 секунд. Grafana и endpoints приёма данных доступны на VPS через loopback.

Alloy собирает метрики Linux и читает логи через Docker API. Prometheus хранит метрики и через Blackbox Exporter проверяет `/health` внутри сети приложения. Loki хранит логи. Настроено хранение данных за 48 часов, размер хранения Prometheus ограничен 256 МБ. Для диагностики используйте `sudo ./scripts/compose-monitoring.sh logs --tail=80`.

### Почтовые уведомления о healthcheck

Grafana проверяет `probe_success` каждые 30 секунд для каждого из пяти сервисов. При сбое она отправляет письмо `Firing` с именем сервиса, после восстановления — `Resolved`.

Для Gmail включите двухэтапную аутентификацию и создайте пароль приложения. После первого запуска откройте на VPS `sudoedit /etc/sangel/monitoring.env` и добавьте настройки SMTP, сохранив существующий пароль Grafana. [Пароли приложений Google](https://support.google.com/accounts/answer/185833)

```dotenv
SANGEL_SMTP_ENABLED=true
SANGEL_SMTP_HOST=smtp.gmail.com:465
SANGEL_SMTP_USER=sender@gmail.com
SANGEL_SMTP_PASSWORD='пароль приложения'
SANGEL_SMTP_FROM_ADDRESS=sender@gmail.com
SANGEL_ALERT_EMAIL=recipient@example.com
```

На Timeweb Cloud проверьте доступ к `smtp.gmail.com:465`. Если исходящий порт заблокирован, разблокируйте его в панели провайдера. [Ограничения Timeweb Cloud](https://timeweb.cloud/docs/cloud-servers/limitations)

Для SMTP на порту 587 с STARTTLS добавьте `SANGEL_SMTP_STARTTLS_POLICY=MandatoryStartTLS` и поменяйте порт в `SANGEL_SMTP_HOST`.

Примените настройки из каталога мониторинга на VPS:

```bash
sudo ./scripts/compose-monitoring.sh up -d --no-deps grafana
```

В Grafana откройте **Alerting → Notification configuration → Contact points**. Карточка **Sangel Health Email** показывает состояние доставки. Чтобы сразу проверить SMTP, откройте **New contact point**, выберите **Email**, введите адрес получателя и нажмите **Test → Send test notification**. После проверки форму можно закрыть. Состояние правила видно в **Alerting → Alert rules → Sangel → Sangel healthcheck failed**.

## Документация

[Сайт MkDocs](https://moskaletsd.github.io/sangel-microservices/) · [Swagger в Yandex Cloud](https://api.danmos.ru/api-docs/) · [Коллекция и окружения Postman](docs/postman/)

В виртуальном окружении Python 3.12 из корня проекта выполните команды ниже. После изменений контракта обновите экспорты и добавьте их в тот же коммит.

```bash
pip install -r requirements-docs.txt
python scripts/build-postman.py
npx --yes @redocly/cli@2 lint api-gateway/openapi.yaml
mkdocs build --strict
mkdocs serve
```

Сайт откроется на http://127.0.0.1:8000. При изменении документации в main GitHub Actions проверяет контракт, актуальность коллекции и сборку сайта перед публикацией.

## Сценарии нагрузки

[Сценарии k6](load-tests/) проверяют вход, чтение каталога, профиля, заявок и отчёта, а также обновление тестового профиля через API Gateway. В инструкции приведены профили, ограничения стенда и целевые показатели производительности.

[Облачное испытание каталога](load-tests/cloud/) включает профиль чтения k6, сравнение метрик в Grafana и настройку HPA для company-service в Yandex Managed Kubernetes.
