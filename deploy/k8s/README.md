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

## Демонстрационный стенд

Профиль `yandex-demo` использует три узла Managed Kubernetes в разных зонах. На каждом узле размещается по реплике каждого сервиса. Данные трёх PostgreSQL и RabbitMQ хранятся на отдельных PVC. Пятый том нужен Caddy для сертификатов. Прокси и хранилища остаются в одном экземпляре.

1. Подготовьте кластер с классом хранения `yc-network-ssd`. Разрешите мастеру создавать Network Load Balancer, узлу – читать образы из реестра. Для входящих запросов балансировщика нужны TCP 32080 и 32443, а также правила проверок состояния. Оставьте базы и брокер внутри сети кластера.
2. Соберите пять образов по инструкции для Yandex с общим тегом Git. Укажите адрес реестра в `REGISTRY` (включая cr.yandex) и тег в `TAG`. Выберите контекст кластера. В новом namespace sangel один раз выполните блок создания секретов из раздела «Локальная проверка», заменив context на имя облачного контекста. Не меняйте секреты для существующих томов.
3. Выполните команды из корня проекта. Профиль запускает StatefulSet, затем Job и Deployment. Сервис шлюза остаётся внутренним.

```bash
context=sangel-dz9
./scripts/deploy-k8s.sh yandex-demo "$context" "$REGISTRY" "$TAG"
kubectl --context "$context" apply -f deploy/k8s/yandex-demo/lb.yaml
kubectl --context "$context" -n sangel get svc edge
```

4. Задайте запись A для api.danmos.ru по значению EXTERNAL-IP. При использовании другого домена измените Caddyfile в edge.yaml и адреса документации. После обновления DNS запустите HTTPS-прокси.

```bash
kubectl --context "$context" apply -f deploy/k8s/yandex-demo/edge.yaml
kubectl --context "$context" -n sangel rollout status deployment/edge
curl -fsS https://api.danmos.ru/health
curl -fsS https://api.danmos.ru/api/v1/categories
```

После защиты удалите DNS-запись перед освобождением IP. Сохраните нужные данные и удалите сервис edge, дождитесь удаления балансировщика. Затем удалите выделенные ресурсы стенда и проверьте оставшиеся диски, образы, адреса и роли сервисных аккаунтов.

## Непрерывная доставка в Yandex Cloud

[Cloud CI/CD](../../.github/workflows/deploy-cloud.yml) запускается при push в ветку `cloud-deploy`. Ветка `main` обслуживает VPS и GitHub Pages. Перед выпуском перенесите изменения из main в cloud-deploy и проверьте diff.

1. GitHub Actions собирает TypeScript и проверяет манифесты через Kustomize.
2. Пять параллельных заданий публикуют образы linux/amd64 с полным SHA коммита.
3. В существующем namespace `sangel` запускаются три Job подготовки схем. Затем обновляются пять Deployment профиля `yandex-demo`. Реплики каждой версии распределяются по трём зонам. На обновлении Kubernetes заменяет по одной реплике каждого сервиса без дополнительного пода. Для демонстрации каждый под запрашивает 100m CPU без верхнего лимита. Сервисы, базы, RabbitMQ, Caddy и диски остаются на месте.
4. После rollout пайплайн сверяет образы с SHA, запускает проверку API внутри кластера и запрашивает по HTTPS пути `/health`, `/api/v1/categories` и `/api-docs/`. Для повторного запуска используйте Actions → Cloud CI/CD → Re-run all jobs.

### Подключение нового стенда

В блоке env workflow задайте реестр, HTTPS-адрес мастера, ID аккаунта CI и домен. В [cluster-ca.crt](yandex-demo/cluster-ca.crt) сохраните публичный сертификат CA мастера. Для GitHub Actions нужен доступ к TCP 443 мастера. При удалении стенда удалите отдельную группу sangel-ci-master и федерацию вместе с аккаунтом CI.

Федерация GitHub использует issuer `https://token.actions.githubusercontent.com`, audience `https://github.com/moskaletsd` и точный subject `repo:moskaletsd@67930651/sangel-microservices@1486826804:ref:refs/heads/cloud-deploy`. Назначьте аккаунту роль `container-registry.images.pusher` на целевой реестр. Для входа используются краткосрочные токены. Обновите ID в RoleBinding и примените [права CI](yandex-demo/ci-role.yaml) из административного контекста. Доступ на создание Job и изменение Deployment даёт возможность запускать код с доступом к данным приложения. Разрешайте push только доверенным участникам.

Для отката выпустите исправленный коммит или верните предыдущую ревизию командой `kubectl -n sangel rollout undo deployment/<сервис>`. Проверьте совместимость схемы базы перед откатом.
