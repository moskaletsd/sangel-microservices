# ЛР7. Развёртывание Sangel в Kubernetes

Манифесты описывают два окружения. `local` запускает PostgreSQL и RabbitMQ внутри kind и открывает API по адресу `http://127.0.0.1:18080`. `yandex` использует облачный PostgreSQL, три реплики приложений, RabbitMQ Operator и шаблон публичного ALB.

`scripts/deploy-k8s.sh` использует указанный контекст Kubernetes, ждёт готовности брокера, выполняет три Job подготовки баз и только после их завершения запускает приложения. Проверки подов используют существующий `/health`. Существующий Docker Compose сохраняет подготовку базы при старте.

## Локальная проверка

Нужны Docker Desktop, `kind` и `kubectl`. Выполняйте команды из корня репозитория.

Создайте тестовый кластер и соберите образы для него:

```bash
kind create cluster --name sangel --config deploy/k8s/local/kind.yaml
context=kind-sangel
tag="local-$(date +%s)"

for service in api-gateway user-service company-service order-service analytics-service; do
  docker build -f "$service/Dockerfile" -t "sangel-${service}:$tag" .
  kind load docker-image --name sangel "sangel-${service}:$tag"
done
```

Один раз создайте namespace и секреты для этого локального кластера. При повторном развёртывании используйте существующие секреты, пока базы хранятся на тех же томах.

```bash
kubectl --context "$context" apply -f deploy/k8s/namespace.yaml

for db in user company order; do
  kubectl --context "$context" -n sangel create secret generic "${db}-db" \
    --from-literal=DB_HOST="${db}-db" --from-literal=DB_PORT=5432 \
    --from-literal=DB_USER=postgres --from-literal=DB_PASSWORD="$(openssl rand -hex 24)"
done

rabbit_pass=$(openssl rand -hex 24)
kubectl --context "$context" -n sangel create secret generic sangel-rabbitmq-local \
  --from-literal=RABBITMQ_DEFAULT_USER=sangel --from-literal=RABBITMQ_DEFAULT_PASS="$rabbit_pass"
kubectl --context "$context" -n sangel create secret generic sangel-amqp \
  --from-literal=RABBITMQ_URL="amqp://sangel:$rabbit_pass@rabbitmq:5672"
unset rabbit_pass

kubectl --context "$context" -n sangel create secret generic sangel-jwt \
  --from-literal=JWT_ACCESS_SECRET="$(openssl rand -hex 32)" \
  --from-literal=JWT_REFRESH_SECRET="$(openssl rand -hex 32)"

./scripts/deploy-k8s.sh local "$context" "$tag"
```

Проверьте вход через NodePort и состояние двух реплик API Gateway:

```bash
curl -fsS http://127.0.0.1:18080/health
curl -fsS http://127.0.0.1:18080/api/v1/categories
kubectl --context "$context" -n sangel get pods,svc,jobs
```

Для демонстрации восстановления удалите **один** под API Gateway в локальном кластере и посмотрите, как Kubernetes создаёт замену:

```bash
pod=$(kubectl --context "$context" -n sangel get pods -l app=api-gateway \
  -o jsonpath='{.items[0].metadata.name}')
kubectl --context "$context" -n sangel delete "pod/$pod" --wait=false
curl -fsS http://127.0.0.1:18080/api/v1/categories
kubectl --context "$context" -n sangel rollout status deployment/api-gateway
```

## Yandex Cloud

### 1. Ресурсы и доступ

Понадобятся VPC и подсети из ДЗ7 в зонах `ru-central1-a`, `ru-central1-d` и `ru-central1-e`, региональный Managed Kubernetes с рабочим узлом в каждой зоне, приватный кластер Managed PostgreSQL и Container Registry. Настройте `kubectl` на выделенный облачный кластер. Для приватного API Kubernetes выполняйте команды с машины, у которой есть маршрут в эту VPC. У рабочих узлов должен быть доступ к Container Registry и реестру образов RabbitMQ. [Быстрый старт Managed Kubernetes](https://yandex.cloud/ru/docs/managed-kubernetes/quickstart)

В группах безопасности разрешите ALB доступ к NodePort `30080` и служебным портам контроллера, включая `10501`, где его требует конфигурация. Для PostgreSQL разрешите порт `6432` от подсетей рабочих узлов и назначьте приложение в приватные подсети. Политика `gateway-from-balancer` содержит три подсети ALB из ДЗ7. Если меняете их диапазоны, обновите политику вместе с облачными правилами. Включите поддержку NetworkPolicy при настройке кластера. [Правила для ALB и Kubernetes](https://yandex.cloud/ru/docs/application-load-balancer/tools/k8s-ingress-controller/security-groups)

### 2. Секреты и брокер

Создайте базы `user_db`, `company_db` и `order_db` в одном кластере PostgreSQL. Отдельная роль каждого сервиса должна иметь права на подготовку схемы и запись в свою БД. Настройте автоматические резервные копии. Для адреса приложения используйте FQDN пишущего узла. [Подключение к PostgreSQL](https://yandex.cloud/ru/docs/managed-postgresql/operations/connect/fqdn)

Создайте namespace и установите RabbitMQ Cluster Operator по его документации. Получите сертификат брокера с SAN `rabbitmq.sangel.svc.cluster.local`, сертификат его CA и корневой сертификат PostgreSQL. Ниже `config_dir` указывает на защищённый каталог **вне репозитория** с этими файлами и файлами окружения. [Установка RabbitMQ Operator](https://www.rabbitmq.com/kubernetes/operator/install-operator)

| Secret | Ключи файла окружения |
| --- | --- |
| `user-db`, `company-db`, `order-db` | `DB_HOST`, `DB_PORT=6432`, `DB_USER`, `DB_PASSWORD` |
| `sangel-jwt` | Разные значения `JWT_ACCESS_SECRET` и `JWT_REFRESH_SECRET` |
| `sangel-amqp` | `RABBITMQ_URL=amqps://<user>:<password>@rabbitmq.sangel.svc.cluster.local:5671` |
| `sangel-sentry` (при использовании Sentry) | `SENTRY_DSN` |

```bash
context='<облачный контекст из kubectl config get-contexts>'
config_dir='<путь к защищённому каталогу>'
kubectl --context "$context" apply -f deploy/k8s/namespace.yaml
kubectl --context "$context" -n sangel create secret tls rabbitmq-server-tls \
  --cert="$config_dir/rabbitmq-server.crt" --key="$config_dir/rabbitmq-server.key"
kubectl --context "$context" -n sangel create configmap sangel-ca \
  --from-file=postgres.crt="$config_dir/postgres-ca.crt" \
  --from-file=rabbitmq.crt="$config_dir/rabbitmq-ca.crt"

kubectl --context "$context" apply -k deploy/k8s/yandex/broker
kubectl --context "$context" -n sangel wait --for=condition=AllReplicasReady \
  rabbitmqcluster/rabbitmq --timeout=360s
```

Для первого запуска используйте учётные данные из `rabbitmq-default-user` или заведите отдельного пользователя с правами на очереди и exchange Sangel. Кодируйте специальные символы логина и пароля для AMQP URL. Сохраните соответствующие значения в файлах `user-db.env`, `company-db.env`, `order-db.env`, `sangel-jwt.env`, `sangel-amqp.env`. Передайте их в Secret:

```bash
for name in user-db company-db order-db sangel-jwt sangel-amqp; do
  kubectl --context "$context" -n sangel create secret generic "$name" \
    --from-env-file="$config_dir/$name.env"
done
```

### 3. Образы и приложение

Авторизуйте Docker в Container Registry и выдайте сервисному аккаунту рабочих узлов право читать образы. Укажите адрес реестра и тег версии, которую собираете. Пример рассчитан на рабочие узлы AMD64. [Container Registry](https://yandex.cloud/ru/docs/container-registry/quickstart/)

```bash
registry='cr.yandex/<registry-id>'
tag=$(git rev-parse --short HEAD)
yc container registry configure-docker

for service in api-gateway user-service company-service order-service analytics-service; do
  docker buildx build --platform linux/amd64 --push \
    -f "$service/Dockerfile" -t "$registry/sangel-${service}:$tag" .
done

./scripts/deploy-k8s.sh yandex "$context" "$registry" "$tag"
```

Подготовка схемы использует TypeORM в отдельных Job. Этот порядок проверяется на пустых базах. Для переноса существующих данных с VPS заранее проверьте восстановление дампов и backfill. В частности, при наличии старых заявок без `company_id` задаче подготовки `order_db` нужен работающий `company-service` с уже перенесённым каталогом. Перед обновлением существующих баз проверьте изменения схемы и сделайте резервную копию.

### 4. Публичный вход и проверка

Установите ALB Ingress Controller. Откройте `yandex/ingress.yaml.example`, заполните класс Ingress, идентификаторы подсетей и группы безопасности, зарезервированный IPv4, домен и ID сертификата Certificate Manager. Сохраните заполненную конфигурацию вне репозитория. Примените её и укажите для домена A-запись с адресом ALB. Публичные пути в шаблоне – `/health` и `/api/v1`. [Конфигурация ALB Ingress](https://yandex.cloud/ru/docs/application-load-balancer/k8s-ref/ingress)

```bash
kubectl --context "$context" apply -f "$config_dir/sangel-ingress.yaml"
kubectl --context "$context" -n sangel get nodes,pods,svc,jobs,ingress -o wide
curl -fsS https://api.example.com/health
curl -fsS https://api.example.com/api/v1/categories
```

Замените `api.example.com` своим доменом. Для отчёта сохраните вывод состояния подов, успешный запрос к API и вывод Kubernetes после удаления одной реплики на учебном стенде.

## Непрерывная доставка в Yandex Cloud

[Cloud CI/CD](../../.github/workflows/deploy-cloud.yml) проверяет сборку TypeScript и манифесты на pull request в `main` или `cloud-deploy`. При пуше в `cloud-deploy` после проверок он публикует пять образов AMD64 с полным SHA коммита, запускает задачи подготовки схем и ждёт готовности всех Deployment. Затем [Job проверки API](yandex/verify/verify-api.yaml) запрашивает `/health` и `/api/v1/categories` через сервис API Gateway внутри кластера. Два запуска для `cloud-deploy` выполняются последовательно. Рабочий процесс `Deploy backend` для Timeweb запускается своей веткой `main`.

Перед первым запуском подготовьте облачную инфраструктуру по инструкции выше. Пайплайн создаёт или обновляет объекты приложения в `sangel` и использует существующие базы, RabbitMQ, ConfigMap и секреты. Файл [ci-role.yaml](yandex/ci-role.yaml) описывает необходимые Kubernetes-разрешения. Он не предоставляет прямой доступ к чтению Secrets или изменениям в других пространствах имён.

1. Создайте сервисный аккаунт в каталоге кластера. Назначьте ему `container-registry.images.pusher` на реестр `sangel` и `k8s.viewer` на кластер `sangel-k8s`.
2. Создайте федерацию рабочих нагрузок GitHub Actions с issuer `https://token.actions.githubusercontent.com`, JWKS `https://token.actions.githubusercontent.com/.well-known/jwks` и audience `https://github.com/moskaletsd`. Свяжите её с сервисным аккаунтом для subject `repo:moskaletsd@67930651/sangel-microservices@1486826804:ref:refs/heads/cloud-deploy`. GitHub добавляет неизменяемые ID владельца и репозитория в субъект этого проекта. Пайплайн обменивает OIDC-токен на временный IAM-токен. [Формат субъекта GitHub](https://docs.github.com/en/actions/reference/security/oidc) и [интеграция с Yandex Cloud](https://yandex.cloud/en/docs/iam/tutorials/wlif-github-integration)
3. Из корня репозитория в терминале с административным доступом к целевому кластеру, например Yandex Cloud Shell, выполните команды ниже. Подставьте ID созданного сервисного аккаунта.

   ```bash
   account_id='<ID сервисного аккаунта>'
   kubectl apply -f deploy/k8s/yandex/ci-role.yaml
   kubectl -n sangel create rolebinding sangel-cloud-deploy \
     --role sangel-cloud-deploy --user "$account_id" \
     --dry-run=client -o yaml | kubectl apply -f -
   ```

4. В GitHub откройте **Settings → Secrets and variables → Actions → Variables**. Задайте `YC_CI_SERVICE_ACCOUNT_ID` (ID сервисного аккаунта), `YC_REGISTRY_ID` (ID реестра без `cr.yandex/`) и `YC_CLUSTER_ID` (ID кластера). После пересоздания стенда обновите все три значения. Если обязательная настройка отсутствует, проверка конфигурации для ветки доставки завершится ошибкой.
5. Отправьте проверенный коммит в `cloud-deploy` и откройте **Actions → Cloud CI/CD**. В последнем задании проверьте SHA пяти образов и два ответа с кодом `200`. Для повторного запуска используйте **Re-run all jobs**.

Для дополнительной проверки через публичный ALB из ЛР7 задайте IPv4 в `YC_ALB_IP` и имя хоста Ingress в `YC_ALB_HOST` (по умолчанию `sangel.example.test`). Если задан IP, оба внешних HTTP-запроса также должны вернуть код `200`.

При временном сетевом сбое Kubernetes API скрипт повторяет операции. При повторном запросе на создание Job имена задач остаются теми же. Если API сообщил о существующих задачах, скрипт проверяет наличие всех трёх перед ожиданием результата.

Для отката приложения в Cloud Shell найдите нужную ревизию каждого Deployment через `kubectl -n sangel rollout history deployment/<сервис>`. Примените её командой `kubectl -n sangel rollout undo deployment/<сервис> --to-revision=<ревизия>` и дождитесь `kubectl -n sangel rollout status deployment/<сервис> --timeout=240s`. Откат Deployment меняет версию контейнера. Если релиз менял схему PostgreSQL, сначала проверьте её совместимость с выбранной версией приложения.
