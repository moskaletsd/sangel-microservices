# Запуск и VPS

## Локальная среда

Из корня проекта с Docker Compose выполните команды ниже. Для тестового наполнения нужен Node.js 22.

```bash
docker compose up --build -d --wait
curl -fsS http://localhost:3000/health
node scripts/seed.mjs
```

Сохраните выведенные тестовые данные для [Postman](postman.md). Откройте [локальный Swagger](http://localhost:3000/api-docs/). После проверки выполните `docker compose down`, чтобы остановить контейнеры с сохранением томов.

## VPS Timeweb

На подготовленном сервере Ubuntu в каталоге проекта выполните команды для обновления приложения и проверки контейнеров.

```bash
sudo env COMPOSE_PARALLEL_LIMIT=1 ./scripts/deploy.sh
sudo ./scripts/compose-prod.sh ps
curl -fsS http://127.0.0.1/health
```

Конфигурация Compose задаёт имена сервисов и подключения. Пароли трёх баз берутся из `SANGEL_USER_DB_PASSWORD`, `SANGEL_COMPANY_DB_PASSWORD`, `SANGEL_ORDER_DB_PASSWORD`. Из `SANGEL_RABBITMQ_PASSWORD` формируется `RABBITMQ_URL`. Для JWT нужны разные `SANGEL_JWT_ACCESS_SECRET` и `SANGEL_JWT_REFRESH_SECRET`. Храните значения на сервере.

[Инструкция по подготовке VPS](https://github.com/moskaletsd/sangel-microservices#развёртывание-на-vps)
