# Postman

[Все запросы и примеры ответов](reference.md)

Импортируйте в Postman через **Import → Files** [коллекцию Sangel](postman/Sangel.postman_collection.json) и одно окружение.

| Файл | baseUrl | Назначение |
| --- | --- | --- |
| [cloud](postman/cloud.postman_environment.json) | `https://api.danmos.ru/api/v1` | Yandex Managed Kubernetes |
| [local](postman/local.postman_environment.json) | `http://localhost:3000/api/v1` | Полный сценарий с тестовым пользователем |
| [vps](postman/vps.postman_environment.json) | `http://72.56.22.182/api/v1` | Публичный каталог без передачи паролей по HTTP |

## Облачное приложение

Выберите **Sangel cloud**, откройте папку **Cloud · Проверка API без учётных данных** и нажмите **Run**. У обоих запросов выставлен No Auth. Четыре проверки сопоставляют статус и структуру каждого ответа с контрактом.

| Запрос | Ожидаемый результат |
| --- | --- |
| GET /categories | 200, поле `data` содержит массив |
| GET /profile без токена | 401, поле `error.code` равно 401 |

Запуск из терминала после скачивания коллекции и окружения в один каталог

```bash
npx --yes newman run Sangel.postman_collection.json -e cloud.postman_environment.json \
  --folder 'Cloud · Проверка API без учётных данных'
```

## Сквозная проверка

1. [Запустите локальный стенд](run.md), создайте тестового пользователя и выберите **Sangel local**.
2. Заполните локальные значения `email` и `password`. Оставьте токены пустыми.
3. Откройте папку **E2E · Вход и просмотр каталога** и нажмите **Run**. После входа скрипт Post-response запишет `accessToken` и `refreshToken`. Профиль наследует Bearer коллекции. Категории доступны без JWT.
4. Для запросов к отдельным объектам укажите их идентификаторы в окружении, например `service_id`. Фильтры включаются на вкладке Params.
5. Раскройте сохранённые примеры у запросов списка категорий и профиля. Сравните успешный ответ с ошибкой 401 при отсутствии токена.

Папки user-service, company-service, order-service и analytics-service повторяют распределение маршрутов шлюза. Запросы изменения данных выполняйте по отдельности на тестовом стенде. Не публикуйте заполненные окружения.
