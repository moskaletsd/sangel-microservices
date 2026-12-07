# Sangel Microservices

## Развёртывание на VPS

Скрипты рассчитаны на новый VPS с **Ubuntu 24.04 LTS или 26.04 LTS** и доступом по SSH с `sudo`. В настройках firewall провайдера и в локальном firewall, если он включён, разрешите входящий TCP на порт **22** для SSH и **80** для nginx. Для HTTPS понадобится также **443**.

### Первый запуск

После загрузки этих изменений в GitHub выполните на VPS следующие команды. Если на сервере ещё нет Git, установите его командой `sudo apt-get update && sudo apt-get install -y git`.

```bash
git clone https://github.com/moskaletsd/sangel-microservices.git
cd sangel-microservices
sudo ./scripts/setup-server.sh
sudo ./scripts/deploy.sh
```

`setup-server.sh` устанавливает Docker Engine, Docker Compose и nginx и включает их автозапуск. `deploy.sh` создаёт пароли PostgreSQL, RabbitMQ и ключи JWT, собирает контейнеры, ждёт прохождения проверок готовности и включает сайт nginx.

На VPS с 2 ГБ RAM и без swap добавьте 2 ГБ swap перед первой сборкой. Запускайте развёртывание командой `sudo env COMPOSE_PARALLEL_LIMIT=1 ./scripts/deploy.sh`, чтобы ограничить параллелизм сборки.

nginx проксирует запросы к API Gateway на `127.0.0.1:3000`. Микросервисы, базы и RabbitMQ доступны внутри сети Compose. Из браузера откройте `http://SERVER_IP/` для Swagger UI. С другого компьютера можно проверить доступность сервера и маршрута из API Gateway в микросервис.

```bash
curl -fsS http://SERVER_IP/health
curl -fsS http://SERVER_IP/api/v1/categories
```

### HTTPS с доменом

Для входа и передачи токенов используйте HTTPS. Направьте DNS-запись `A` домена на публичный IPv4 сервера. Если добавляете `AAAA`, укажите доступный публичный IPv6 сервера. Откройте TCP-порт **443** и оставьте **80** доступным для проверки домена и перенаправления на HTTPS.

Выполните `sudoedit /etc/nginx/sites-available/sangel` и замените `server_name _;` на `server_name api.example.com;` со своим доменом. Затем выпустите сертификат Let's Encrypt через Certbot.

```bash
sudo nginx -t && sudo systemctl reload nginx
sudo apt-get install -y certbot python3-certbot-nginx
sudo certbot --nginx --redirect -d api.example.com
curl -fsS https://api.example.com/health
```

### Обновление и диагностика

В каталоге репозитория на VPS выполните следующие команды.

```bash
git pull --ff-only
sudo ./scripts/deploy.sh
```

При повторном запуске используются прежние секреты из `/etc/sangel/production.env`, именованные тома Compose и установленная конфигурация nginx, включая правки Certbot. Храните резервную копию файла секретов вместе с резервными копиями баз. TypeORM синхронизирует схему при запуске, поэтому перед обновлениями с изменениями схемы делайте резервные копии баз.

```bash
sudo ./scripts/compose-prod.sh ps
sudo ./scripts/compose-prod.sh logs --tail=100
sudo journalctl -u nginx -n 50
```

### Автодеплой через GitHub Actions

Workflow `Deploy backend` запускается после `push` в `main`. GitHub Actions подключается к VPS по SSH. Сервер обновляет рабочую копию до `origin/main`, собирает образы и проверяет готовность контейнеров тем же способом, что при обычном развёртывании. Выполните настройку перед первым `push` с файлом workflow.

1. На Mac в каталоге проекта задайте публичный IP VPS и сгенерируйте отдельный SSH-ключ без парольной фразы.

   ```bash
   VPS_IP=SERVER_IP
   ssh-keygen -t ed25519 -N '' -C sangel-github-actions -f ~/.ssh/sangel-actions
   ```

2. Установите команду автодеплоя на VPS и добавьте публичный ключ. Его SSH-сессии могут выполнить только команду `deploy-sangel`. Если проект на сервере хранится в другом каталоге, замените `/root/sangel-microservices` на его фактический путь.

   ```bash
   scp -p scripts/deploy-from-github.sh "root@$VPS_IP:/usr/local/sbin/sangel-deploy-from-github" &&
   deploy_pubkey=$(cat ~/.ssh/sangel-actions.pub) &&
   printf 'restrict,command="/usr/local/sbin/sangel-deploy-from-github /root/sangel-microservices" %s\n' "$deploy_pubkey" | \
     ssh -T "root@$VPS_IP" \
     'umask 077 && mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys'
   ```

3. Получите публичный ключ VPS через своё обычное SSH-подключение. Используйте всю строку, которую напечатает `printf`.

   ```bash
   host_key=$(ssh "root@$VPS_IP" 'cut -d " " -f 1,2 /etc/ssh/ssh_host_ed25519_key.pub') &&
   printf '%s %s\n' "$VPS_IP" "$host_key"
   ```

4. В GitHub откройте **Settings → Secrets and variables → Actions**. Заполните настройки репозитория.

   | Вкладка | Имя | Значение |
   | --- | --- | --- |
   | Variables | `DEPLOY_HOST` | Публичный IPv4 VPS |
   | Variables | `DEPLOY_KNOWN_HOSTS` | Строка из команды выше, начиная с IPv4 |
   | Secrets | `DEPLOY_SSH_KEY` | Полное содержимое приватного ключа `~/.ssh/sangel-actions` с первой и последней строками |

   На Mac приватный ключ можно скопировать в буфер командой `pbcopy < ~/.ssh/sangel-actions`. Убедитесь, что файрвол VPS разрешает SSH-подключение с GitHub Actions. [Инструкция GitHub по секретам](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)

5. Отправьте изменения в `main` и откройте **Actions → Deploy backend**. После успешного прогона в журнале будет строка `Deployed commit` с хешем, а на `http://SERVER_IP/health` API Gateway вернёт статус `ok`. Повторить запуск с текущей `main` можно через **Run workflow**.

## Локальный запуск

Запустите Docker и выполните из каталога проекта.

```bash
docker compose up --build -d --wait
curl -fsS http://localhost:3000/health
```

[Swagger UI](http://localhost:3000/api-docs/) · [RabbitMQ](http://localhost:15672/) (`guest` / `guest`)

Для заполнения локального проекта тестовыми данными запустите `node scripts/seed.mjs` (Node.js 22+). Скрипт выведет данные для входа.

Для остановки выполните `docker compose down`.
