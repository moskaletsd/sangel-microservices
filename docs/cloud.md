# Yandex Managed Kubernetes

[Swagger UI](https://api.danmos.ru/api-docs/) · [Состояние шлюза](https://api.danmos.ru/health) · [Каталог](https://api.danmos.ru/api/v1/categories)

## Путь запроса

Запись A для `api.danmos.ru` ведёт на Yandex Network Load Balancer. Сервис Kubernetes `edge` публикует порты 80 и 443. Caddy перенаправляет HTTP на HTTPS, завершает TLS и передаёт запросы в `api-gateway:3000`. Корневой путь открывает Swagger UI. Браузеру достаточно имени домена.

За шлюзом работают сервисы пользователей, компаний, заказов и аналитики. У первых трёх по отдельному PostgreSQL. RabbitMQ доставляет [события](events.md) между сервисами. Базы и брокер работают как StatefulSet с отдельными постоянными томами. Для данных сертификатов Caddy выделен ещё один том.

## Проверка

```bash
curl -i https://api.danmos.ru/health
curl -i https://api.danmos.ru/api/v1/categories
curl -i https://api.danmos.ru/api/v1/profile
```

Первые два запроса должны вернуть 200. Последний проверяет защиту профиля и без токена должен вернуть 401. Эти два сценария для каталога и профиля можно повторить через [Postman](postman.md).

## Развёртывание

Профиль [yandex-demo](https://github.com/moskaletsd/sangel-microservices/tree/main/deploy/k8s/yandex-demo) использует три рабочих узла в зонах ru-central1-a, ru-central1-d и ru-central1-e. Для каждого из пяти компонентов заданы три реплики. Kubernetes распределяет их по зонам с помощью topologySpreadConstraints.

У Caddy, RabbitMQ и каждого экземпляра PostgreSQL по одной реплике. При отказе зоны с их дисками работа приложения может прерваться. Для варианта с Managed PostgreSQL и ALB предусмотрен отдельный профиль yandex.

[Подготовка кластера и порядок запуска](https://github.com/moskaletsd/sangel-microservices/blob/main/deploy/k8s/README.md#демонстрационный-стенд)
