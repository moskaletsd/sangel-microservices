# Мониторинг

Проверьте [состояние шлюза](https://api.danmos.ru/health). Этот ответ показывает состояние самого шлюза. Готовность всех компонентов проверяйте в Kubernetes.

```bash
kubectl -n sangel get deploy,sts,pods
kubectl -n sangel logs deployment/api-gateway --tail=30
kubectl -n sangel get events --sort-by=.lastTimestamp
```

## Отдельный стенд Grafana на VPS

Этот дашборд относится к контейнерам Timeweb.

На VPS из каталога мониторинга выполните `sudo ./scripts/compose-monitoring.sh ps`. На своём компьютере откройте SSH-туннель и оставьте терминал открытым.

```bash
ssh -N -L 3001:127.0.0.1:3001 root@72.56.22.182
```

1. Откройте [Sangel Monitoring](http://127.0.0.1:3001/d/sangel-observability/sangel-monitoring). Сопоставьте загрузку CPU, памяти, диска и сети с моментом сбоя.
2. Проверьте карточки доступности. Blackbox Exporter опрашивает /health, Prometheus хранит результаты. Grafana может отправить уведомление через SMTP.
3. Выберите контейнер и диапазон времени. Alloy передаёт журналы Docker в Loki. При подключённом Sentry проверьте стек исключения в Issues.
