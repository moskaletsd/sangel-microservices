# События RabbitMQ

Издатели отправляют JSON в обменники типа topic. Ключ маршрутизации определяет, какая очередь получит событие.

| Обменник | Ключи маршрутизации |
| --- | --- |
| user.events | user.registered, user.role.updated |
| company.events | company.created, service.created |
| request.events | request.created, request.status.changed |
| review.events | review.created |

Очередь `analytics.queue` подписана на все четыре обменника по шаблону `#`. В `user.queue` попадает `company.created`, а в `company.queue` — `user.role.updated`.

## Пример создания компании

```json
{"companyId": 15, "title": "Охрана", "ownerId": 7, "timestamp": "2026-12-19T10:00:00Z"}
```

Сообщение получают сервис пользователей и аналитика. При диагностике проверьте привязки очередей в RabbitMQ и журнал потребителя. Типы сообщений и подписки определены в `shared/event-bus/src/events.ts`.
