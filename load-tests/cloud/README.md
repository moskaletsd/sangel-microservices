# Облачное испытание каталога

[Отчёт ЛР8 и результаты двух прогонов](REPORT.md)

Сценарий обращается к GET /api/v1/categories внутри namespace sangel. Публичный шлюз, TLS и клиентская сеть не входят в измерение. Тест использует существующие данные, выполняет только чтение и останавливается при доле неуспешных проверок выше 1 % после первых 10 с. Не запускайте его в чужом кластере.

## Повторение на отдельном стенде

Потребуются kubectl с контекстом тестового кластера, Metrics Server, jq, Python 3.9+ и Docker Compose. Работайте из load-tests/cloud. Для исходного замера нужен стенд с исходными настройками без HPA. На действующем стенде HPA уже включён.

```bash
kubectl config current-context
kubectl -n sangel top pods -l app=company-service
kubectl -n sangel get hpa
export ADMIN_PASSWORD=$(openssl rand -hex 24)
docker compose up -d
bash collect.sh run
```

Во втором терминале в том же каталоге выполните первый прогон. Под k6 ограничен по времени и ресурсам. Перед удалением проверьте статус и сохраните вывод.

```bash
run_catalog() {
  python3 pod.py "$1" | kubectl create -f - || return 1
  kubectl -n sangel wait --for=jsonpath='{.status.phase}'=Succeeded "pod/catalog-$1" --timeout=270s
  kubectl -n sangel logs "catalog-$1" > "run/$1.log"
  tail -35 "run/$1.log"
}
run_catalog before
```

После успешной проверки примените настройки и дождитесь появления актуальной загрузки CPU в TARGETS.

```bash
apps=../../deploy/k8s/yandex-demo/apps
kubectl -n sangel patch deployment company-service --type=strategic --patch-file "$apps/catalog-resources.yaml"
kubectl -n sangel apply -f "$apps/catalog-hpa.yaml"
kubectl -n sangel rollout status deployment/company-service
kubectl -n sangel get hpa company-service -w
```

Прервите наблюдение через Ctrl+C и выполните `run_catalog after`. После возврата к трём репликам остановите collect.sh через Ctrl+C. Импортируйте данные один раз в пустой локальный Prometheus.

```bash
python3 import_metrics.py run
kubectl -n sangel delete pod catalog-before catalog-after
```

Откройте [Grafana](http://127.0.0.1:13009/d/sangel-catalog) и выберите период испытания. Для повторного импорта сохранённого прогона спустя несколько часов нужен новый пустой Prometheus без более свежих данных. Команда `docker compose down` остановит локальный мониторинг.

## Сохранение графиков

Для отчёта я выгрузил временные ряды через API источника Grafana. Команда для экспорта в SVG принимает начало и конец интервала в секундах Unix. Например, для периода из отчёта

```bash
python3 export_charts.py 1797959200 1797959900 > charts.svg
```

Метрики импортируются из снимков и логов. Дашборд показывает выбранный интервал испытания, постоянного опроса облачного кластера после завершения работы нет.
