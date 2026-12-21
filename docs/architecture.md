# Архитектура

На VPS Nginx принимает запрос и передаёт его API Gateway. Шлюз ограничивает частоту запросов и выбирает сервис по пути. Внутренние имена разрешаются в сети Docker Compose.

```mermaid
flowchart TB
  A[Клиент] --> N[Nginx] --> G[API Gateway · 3000]
  G --> U[user-service · 8001]
  G --> C[company-service · 8002]
  G --> O[order-service · 8003]
  G --> R[analytics-service · 8004]
  U --> D1[(user_db)]
  C --> D2[(company_db)]
  O --> D3[(order_db)]
  U & C & O -. события .-> Q[RabbitMQ]
  Q -.-> R
```

| Сервис | Пути после /api/v1 |
| --- | --- |
| user-service | `/auth`, `/profile` |
| company-service | `/companies`, `/categories`, `/services`, `/me/company` |
| order-service | `/requests`, `/reviews`, `/favorites`, личные списки и вложенные заявки и отзывы |
| analytics-service | `/admin` |

Например, карточку услуги возвращает company-service. Запрос `POST /services/{service_id}/requests` шлюз отправляет в order-service. Сервис сохраняет заявку в [своей базе](data.md) и публикует [событие](events.md).
