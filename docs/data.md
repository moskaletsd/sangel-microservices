# Базы данных

Три экземпляра PostgreSQL в Kubernetes разделяют данные по владельцам. Связи между базами логические. Идентификатор клиента в заявке относится к пользователю из другой базы.

```mermaid
erDiagram
  User ||--o{ RefreshSession : sessions
  Company ||--o{ Service : offers
  Service ||--o{ ServiceCategory : links
  Category ||--o{ ServiceCategory : groups
  Service ||--o{ Discount : discounts
```

| База | Модели и назначение |
| --- | --- |
| user_db | User хранит профиль и роль, RefreshSession — сессии обновления токенов |
| company_db | Company и Service описывают поставщика и предложение. ServiceCategory связывает услуги с Category. Discount задаёт скидку |
| order_db | Request хранит заявку и статус, Review — оценку и комментарий, Favorite — сохранённую услугу |

```mermaid
flowchart LR
  U[Клиент] --> A[Request]
  U --> B[Review]
  U --> C[Favorite]
  A & B & C --> S[Услуга]
```

Точные поля и ограничения определены в каталогах `src/entities` каждого сервиса. Для analytics-service отдельная база в Kubernetes не создаётся.
