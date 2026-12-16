# Инфраструктурный контур: Балансировка Traefik и RED-мониторинг в VictoriaMetrics и Grafana

Репозиторий `infra` описывает инфраструктуру проекта в **Cloud.ru Evolution** (Terraform + Ansible): кластер **HashiCorp Consul** (`10.0.0.11–10.0.0.13`), пул серверов приложений **Tornado Blog** (`10.0.0.14–10.0.0.15`), балансировщик **Traefik** с автообнаружением бэкендов из **Consul Catalog** и стек наблюдаемости **VictoriaMetrics + Grafana** с дашбордом по методологии **RED**.

## Архитектура балансировки и наблюдаемости (Задача №5)

Перед пулом серверов приложений **Tornado Blog** развёрнут балансировщик **Traefik**, который автоматически обнаруживает инстансы сервиса через **Consul**, распределяет входящий HTTP-трафик и экспортирует метрики для анализа по фреймворку **RED (Rate, Errors, Duration)**.

### 1. Балансировщик Traefik и автообнаружение через Consul (`roles/traefik`)
* **Установка из официальных релизов:** бинарный файл `traefik` (`v2.11.14`) разворачивается на узле `app-server-2` (`10.0.0.15`) под управлением `systemd` (`traefik.service`).
* **Точки входа (`entryPoints`):**
  * `web` (`:8081`) — приём клиентского HTTP-трафика для приложения;
  * `traefik` (`:8082`) — API, веб-интерфейс и эндпоинт метрик `/metrics`.
* **Интеграция с Consul Catalog (`providers.consulCatalog`):**
  * Traefik подключается к локальному агенту Consul (`127.0.0.1:8500`) и автоматически обнаруживает все здоровые инстансы сервиса `tornado-app` (`10.0.0.14:8888` и `10.0.0.15:8888`) с тегом `traefik.enable=true`.
* **Экспорт Prometheus-метрик (`metrics.prometheus`):**
  * включена детализация по точкам входа, роутерам и сервисам (`addEntryPointsLabels`, `addRoutersLabels`, `addServicesLabels`), публикуются счётчики `traefik_service_requests_total` (с лейблом HTTP-кода `code`) и гистограммы длительности `traefik_service_request_duration_seconds_*`.
* **Регистрация в Consul:** сервис `traefik` (`:8082`) регистрируется в каталоге Consul (`/etc/consul.d/traefik.json`) с healthcheck-проверкой `/metrics`.

### 2. Сбор RED-метрик в VictoriaMetrics (`roles/victoria_metrics`)
* В конфигурацию скрейпинга (`/var/lib/victoria-metrics/vmagent.yml`) добавлен job `traefik` с автообнаружением через `consul_sd_configs` (`services: ['traefik']`) и интервалом опроса `scrape_interval: 15s`.
* `vmagent` автоматически забирает метрики Traefik и передаёт их в хранилище **VictoriaMetrics** (`:8428`).

### 3. Визуализация по методу RED в Grafana и маршрутизация (`roles/grafana`)
* **Автоматический провижининг RED-дашборда (`red_traefik_dashboard.json`):**
  * в Grafana (`grafana/grafana:10.4.1`, порт `3000`) разворачивается дашборд **Traefik RED Dashboard (Rate, Errors, Duration)**, подключённый к источнику данных **VictoriaMetrics**:
    * **Errors:** отношение количества ошибок `5xx` к общему числу обработанных запросов (`%`);
    * **Duration:** среднее время ответа сервиса (`ms`);
    * **Rate:** интенсивность запросов в секунду (`req/s`) и суммарное количество запросов с разбивкой по HTTP-кодам ответа (`200`, `300`, `400`, `500`).
* **Доменная маршрутизация через Nginx:**
  * в `/etc/nginx/sites-available/monitoring.conf` настроено проксирование внешних доменов:
    * `app.<PUBLIC_IP>.nip.io` -> `http://localhost:8081` (балансировщик Traefik -> пул `tornado-app`);
    * `traefik.<PUBLIC_IP>.nip.io` -> `http://localhost:8082` (веб-дашборд и API Traefik);
    * `vm.<PUBLIC_IP>.nip.io` -> `http://localhost:8428` (интерфейс VictoriaMetrics / `vmagent`);
    * `grafana.<PUBLIC_IP>.nip.io` -> `http://localhost:3000` (интерфейс Grafana).

## Запуск развёртывания

```bash
ansible-playbook -i environments/prod/hosts playbooks/monitoring.yml
```

## Ключевые файлы и роли
* `playbooks/monitoring.yml` — единый плейбук развёртывания Traefik, VictoriaMetrics и Grafana.
* `roles/traefik/` — установка Traefik `v2.11.14`, настройка `consulCatalog`, экспорт Prometheus-метрик и регистрация в Consul.
* `roles/victoria_metrics/` — установка VictoriaMetrics, `vmagent` и `vmctl`, автообнаружение целей через `consul_sd_configs` (включая `traefik`).
* `roles/grafana/` — запуск Grafana, автопровижининг источника данных VictoriaMetrics и JSON-дашбордов (включая `red_traefik_dashboard.json`), настройка доменов в Nginx.
