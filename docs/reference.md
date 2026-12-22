# Справочник коллекции Postman

Страница сформирована из [экспорта Postman](postman/Sangel.postman_collection.json). [Настройка окружения и запуск](postman.md).

## Cloud · Проверка API без учётных данных

Выберите Sangel cloud и запустите папку целиком. Запросы не изменяют данные.

### GET /categories · 200

`GET {{baseUrl}}/categories`

Проверка без токена. Ожидается HTTP 200.

**200 · Пустой каталог**

```json
{
  "data": []
}
```

### GET /profile · 401

`GET {{baseUrl}}/profile`

Проверка без токена. Ожидается HTTP 401.

**401 · Без токена**

```json
{
  "error": {
    "code": 401,
    "message": "No token provided"
  }
}
```

## E2E · Вход и просмотр каталога

Задайте email и password тестового пользователя локально. Запустите папку по порядку.

### Вход

`POST {{baseUrl}}/auth/login`

Вход. Публичный запрос.

```json
{
  "email": "{{email}}",
  "password": "{{password}}"
}
```

### Получить профиль

`GET {{baseUrl}}/profile`

Получить профиль. Требуется JWT.

**401 · Без токена**

```json
{
  "error": {
    "code": 401,
    "message": "No token provided"
  }
}
```

### Список категорий

`GET {{baseUrl}}/categories`

Список категорий. Публичный запрос.

**200 · Пустой каталог**

```json
{
  "data": []
}
```

## user-service

Вход, JWT и профиль пользователя.

### Вход

`POST {{baseUrl}}/auth/login`

Вход. Публичный запрос.

```json
{
  "email": "{{email}}",
  "password": "{{password}}"
}
```

### Выход

`POST {{baseUrl}}/auth/logout`

Выход. Публичный запрос.

```json
{
  "refresh_token": "{{refreshToken}}"
}
```

### Текущий пользователь

`GET {{baseUrl}}/auth/me`

Текущий пользователь. Требуется JWT.

**401 · Без токена**

```json
{
  "error": {
    "code": 401,
    "message": "No token provided"
  }
}
```

### Обновить токены

`POST {{baseUrl}}/auth/refresh`

Обновить токены. Публичный запрос.

```json
{
  "refresh_token": "{{refreshToken}}"
}
```

### Регистрация

`POST {{baseUrl}}/auth/register`

Регистрация. Публичный запрос.

```json
{
  "email": "{{email}}",
  "password": "{{password}}",
  "first_name": "Анна",
  "last_name": "Иванова"
}
```

### Обновить профиль

`PUT {{baseUrl}}/profile`

Обновить профиль. Требуется JWT.

```json
{
  "first_name": "Пример",
  "last_name": "Пример",
  "middle_name": "Пример"
}
```

### Получить профиль

`GET {{baseUrl}}/profile`

Получить профиль. Требуется JWT.

**401 · Без токена**

```json
{
  "error": {
    "code": 401,
    "message": "No token provided"
  }
}
```

### Сменить пароль

`PUT {{baseUrl}}/profile/password`

Сменить пароль. Требуется JWT.

```json
{
  "old_password": "Пример",
  "new_password": "Пример"
}
```

## company-service

Компании, категории, скидки и услуги.

### Список компаний

`GET {{baseUrl}}/companies`

Список компаний. Публичный запрос.

Параметры запроса — `page`, `page_size`, `search`, `sort_by`, `sort_order`.

**200 · Пустой каталог**

```json
{
  "data": {
    "data": [],
    "pagination": {
      "total": 0,
      "page": 1,
      "page_size": 20,
      "total_pages": 0
    }
  }
}
```

### Создать компанию

`POST {{baseUrl}}/companies`

Создать компанию. Требуется JWT.

```json
{
  "title": "Охрана Плюс"
}
```

### Детали компании

`GET {{baseUrl}}/companies/{{company_id}}`

Детали компании. Публичный запрос.

### Обновить компанию

`PUT {{baseUrl}}/companies/{{company_id}}`

Обновить компанию. Требуется JWT.

```json
{
  "title": "Пример",
  "description": "Пример",
  "logo_url": "Пример",
  "website": "Пример"
}
```

### Удалить компанию

`DELETE {{baseUrl}}/companies/{{company_id}}`

Удалить компанию. Требуется JWT.

### Услуги компании

`GET {{baseUrl}}/companies/{{company_id}}/services`

Услуги компании. Публичный запрос.

Параметры запроса — `page`, `page_size`, `category_id`, `sort_by`, `sort_order`.

### Создать услугу

`POST {{baseUrl}}/companies/{{company_id}}/services`

Создать услугу. Требуется JWT.

```json
{
  "name": "Охрана объекта",
  "price": 1500
}
```

### Моя компания

`GET {{baseUrl}}/me/company`

Моя компания. Требуется JWT.

### Каталог услуг

`GET {{baseUrl}}/services`

Каталог услуг. Публичный запрос.

Параметры запроса — `page`, `page_size`, `search`, `company_id`, `category_id`, `price_min`, `price_max`, `with_discount`, `sort_by`, `sort_order`.

**200 · Пустой каталог**

```json
{
  "data": {
    "data": [],
    "pagination": {
      "total": 0,
      "page": 1,
      "page_size": 20,
      "total_pages": 0
    }
  }
}
```

### Детали услуги

`GET {{baseUrl}}/services/{{service_id}}`

Детали услуги. Публичный запрос.

### Обновить услугу

`PUT {{baseUrl}}/services/{{service_id}}`

Обновить услугу. Требуется JWT.

```json
{
  "name": "Пример",
  "description": "Пример",
  "price": 1,
  "is_published": true,
  "category_ids": [
    1
  ]
}
```

### Удалить услугу

`DELETE {{baseUrl}}/services/{{service_id}}`

Удалить услугу. Требуется JWT.

### Получить скидку

`GET {{baseUrl}}/services/{{service_id}}/discount`

Получить скидку. Публичный запрос.

### Создать скидку

`POST {{baseUrl}}/services/{{service_id}}/discount`

Создать скидку. Требуется JWT.

```json
{
  "percentage": 1,
  "start_at": "Пример",
  "end_at": "Пример"
}
```

### Обновить скидку

`PUT {{baseUrl}}/services/{{service_id}}/discount`

Обновить скидку. Требуется JWT.

```json
{
  "percentage": 1,
  "start_at": "Пример",
  "end_at": "Пример"
}
```

### Удалить скидку

`DELETE {{baseUrl}}/services/{{service_id}}/discount`

Удалить скидку. Требуется JWT.

### Список категорий

`GET {{baseUrl}}/categories`

Список категорий. Публичный запрос.

**200 · Пустой каталог**

```json
{
  "data": []
}
```

### Создать категорию

`POST {{baseUrl}}/categories`

Создать категорию. Требуется JWT.

```json
{
  "title": "Пример",
  "is_published": true
}
```

### Все категории, включая скрытые

`GET {{baseUrl}}/categories/all`

Все категории, включая скрытые. Требуется JWT.

### Изменить категорию

`PUT {{baseUrl}}/categories/{{id}}`

Изменить категорию. Требуется JWT.

```json
{
  "title": "Пример",
  "is_published": true
}
```

### Удалить категорию

`DELETE {{baseUrl}}/categories/{{id}}`

Удалить категорию. Требуется JWT.

## order-service

Заявки, отзывы и избранное.

### Заявки компании

`GET {{baseUrl}}/companies/{{company_id}}/requests`

Заявки компании. Требуется JWT.

Параметры запроса — `page`, `page_size`, `status`, `sort_by`, `sort_order`.

### Отзывы о компании

`GET {{baseUrl}}/companies/{{company_id}}/reviews`

Отзывы о компании. Публичный запрос.

Параметры запроса — `page`, `page_size`, `sort_by`, `sort_order`.

### Создать заявку

`POST {{baseUrl}}/services/{{service_id}}/requests`

Создать заявку. Требуется JWT.

```json
{
  "description": "Пример"
}
```

### Отзывы об услуге

`GET {{baseUrl}}/services/{{service_id}}/reviews`

Отзывы об услуге. Публичный запрос.

Параметры запроса — `page`, `page_size`, `sort_by`, `sort_order`.

### Оставить отзыв

`POST {{baseUrl}}/services/{{service_id}}/reviews`

Оставить отзыв. Требуется JWT.

```json
{
  "rating": 5
}
```

### Мои заявки

`GET {{baseUrl}}/me/requests`

Мои заявки. Требуется JWT.

Параметры запроса — `page`, `page_size`, `status`, `sort_by`, `sort_order`.

### Детали заявки

`GET {{baseUrl}}/requests/{{request_id}}`

Детали заявки. Требуется JWT.

### Отменить заявку

`PUT {{baseUrl}}/requests/{{request_id}}/cancel`

Отменить заявку. Требуется JWT.

### Изменить статус

`PUT {{baseUrl}}/requests/{{request_id}}/status`

Изменить статус. Требуется JWT.

```json
{
  "status": "ACCEPTED",
  "reply": "Пример"
}
```

### Мои отзывы

`GET {{baseUrl}}/me/reviews`

Мои отзывы. Требуется JWT.

Параметры запроса — `page`, `page_size`, `sort_by`, `sort_order`.

### Удалить отзыв

`DELETE {{baseUrl}}/reviews/{{review_id}}`

Удалить отзыв. Требуется JWT.

### Добавить в избранное

`POST {{baseUrl}}/favorites/{{service_id}}`

Добавить в избранное. Требуется JWT.

### Удалить из избранного

`DELETE {{baseUrl}}/favorites/{{service_id}}`

Удалить из избранного. Требуется JWT.

### Моё избранное

`GET {{baseUrl}}/me/favorites`

Моё избранное. Требуется JWT.

Параметры запроса — `page`, `page_size`.

## analytics-service

Отчёты и административные операции.

### Список компаний

`GET {{baseUrl}}/admin/companies`

Список компаний. Требуется JWT.

Параметры запроса — `page`, `page_size`, `search`, `sort_by`, `sort_order`.

### Отчёт по компании

`GET {{baseUrl}}/admin/companies/{{company_id}}/report`

Отчёт по компании. Требуется JWT.

Параметры запроса — `from`, `to`.

### Отчёт по активности

`GET {{baseUrl}}/admin/reports/activity`

Отчёт по активности. Требуется JWT.

Параметры запроса — `period`, `from`, `to`.

### Все заявки

`GET {{baseUrl}}/admin/requests`

Все заявки. Требуется JWT.

Параметры запроса — `page`, `page_size`, `status`, `company_id`, `sort_by`, `sort_order`.

### Список пользователей

`GET {{baseUrl}}/admin/users`

Список пользователей. Требуется JWT.

Параметры запроса — `page`, `page_size`, `search`, `role`, `sort_by`, `sort_order`.

### Детали пользователя

`GET {{baseUrl}}/admin/users/{{user_id}}`

Детали пользователя. Требуется JWT.

### Удалить пользователя

`DELETE {{baseUrl}}/admin/users/{{user_id}}`

Удалить пользователя. Требуется JWT.
