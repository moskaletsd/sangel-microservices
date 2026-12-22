# Swagger UI

[Скачать контракт OpenAPI 3.0.3](openapi.yaml) · [Выполнить запрос в Yandex Cloud](https://api.danmos.ru/api-docs/)

Базовый адрес облачного API – `https://api.danmos.ru/api/v1`. На этой странице включены только запросы GET. Для проверки откройте Swagger на шлюзе, выберите **Категории → GET /categories → Try it out → Execute**. Шлюз добавляет префикс `/api/v1`.

Для защищённых операций [запустите проект локально](run.md). Вызовите **POST /auth/login**, скопируйте `data.tokens.access_token` и вставьте в **Authorize** без префикса Bearer. При ошибке проверьте `error.code` и `error.message`. Код 401 указывает на проблему с авторизацией, 403 — на недостаточные права, 429 — на превышение лимита запросов.

<swagger-ui src="openapi.yaml"/>
