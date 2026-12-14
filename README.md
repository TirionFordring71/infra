# Инфраструктурный контур: Мониторинг на базе VictoriaMetrics и Consul Service Discovery

Репозиторий `infra` описывает инфраструктуру проекта в **Cloud.ru Evolution** (Terraform + Ansible): кластер **HashiCorp Consul** (`10.0.0.11–10.0.0.13`), пул серверов приложений **Tornado Blog** (`10.0.0.14–10.0.0.15`) с динамическим получением версии релиза из **Consul KV**, внешний контроллер масштабирования (`scripts/autoscaler.py`) и централизованный стек мониторинга на базе **VictoriaMetrics** и **Grafana**.

## Архитектура системы мониторинга (Задача №4)

Система мониторинга на базе **Prometheus** полностью заменена на **VictoriaMetrics** с автоматическим обнаружением целей через **Consul** и визуализацией в **Grafana**.

### 1. Развёртывание VictoriaMetrics и сбор метрик (`roles/victoria_metrics`)
* **Установка из официальных релизов:** бинарный файл `victoria-metrics-prod` (`v1.101.0`) и пакет утилит `vmutils` (`vmctl-prod`) разворачиваются из официального репозитория VictoriaMetrics на GitHub Releases на узле `app-server-2` (`10.0.0.15`, порт `8428`) под управлением `systemd` (`victoria-metrics.service`).
* **Интервал опроса `90s`:** в конфигурации скрейпинга (`/var/lib/victoria-metrics/vmagent.yml`) установлен глобальный интервал сбора метрик `scrape_interval: 90s`.
* **Автообнаружение через Consul (`consul_sd_configs`):** цели мониторинга автоматически обнаруживаются через локальный агент Consul (`http://localhost:8500`) без ручного указания IP-адресов:
  * `node_exporter` — системные метрики всех узлов кластера (`10.0.0.11–10.0.0.15`, порт `9100`);
  * `tornado_app` — HTTP-пробинг доступности и времени отклика приложения **Tornado Blog** (`:8888`) на всех инстансах пула через **Blackbox Exporter** (`prom/blackbox-exporter:v0.25.0`, порт `9115`);
  * `consul` — метрики состояния серверов и агентов кластера Consul (`/v1/agent/metrics?format=prometheus`, порт `8500`);
  * `victoriametrics` — внутренние метрики хранилища и приёма рядов самой VictoriaMetrics (`:8428`).

### 2. Миграция данных из Prometheus (`vmctl`)
* Вместе с VictoriaMetrics устанавливается утилита **`vmctl-prod`**, обеспечивающая перенос исторических временных рядов из снапшотов Prometheus в хранилище VictoriaMetrics:
  ```bash
  vmctl-prod prometheus --prom-snapshot=/path/to/prometheus/snapshot --vm-addr=http://localhost:8428
  ```
* Устаревший сервис Prometheus полностью выведен из эксплуатации и удалён из кодовой базы репозитория.

### 3. Визуализация в Grafana и маршрутизация по доменам (`roles/grafana`, `vpc.tf`)
* **Автоматический провижининг Grafana (`grafana/grafana:10.4.1`, порт `3000`):**
  * источник данных **VictoriaMetrics** (`http://localhost:8428`) подключается по умолчанию (`isDefault: true`);
  * автоматически разворачиваются дашборды **VictoriaMetrics & Infrastructure** (состояние таргетов, объём записанных метрик, доступная память нод) и **Tornado Blog Application Metrics** (доступность инстансов приложения HTTP `200`, задержка ответа `probe_duration_seconds`, коды ответов).
* **Регистрация в Consul и доменная маршрутизация:**
  * сервисы `victoria-metrics` (`:8428`) и `grafana` (`:3000`) регистрируются в каталоге **Consul** (`victoria-metrics.service.consul` и `grafana.service.consul`);
  * в Terraform (`vpc.tf`) открыты правила безопасности для HTTP/HTTPS (`80`, `443`) и внутреннего трафика мониторинга (`3000–9100` в подсети `10.0.0.0/24`);
  * **Nginx** на порту `80` маршрутизирует внешние и внутренние доменные запросы (`vm.<PUBLIC_IP>.nip.io` / `victoria-metrics.service.consul` → `:8428`, `grafana.<PUBLIC_IP>.nip.io` / `grafana.service.consul` → `:3000`).

## Запуск развёртывания мониторинга

```bash
ansible-playbook -i environments/prod/hosts playbooks/monitoring.yml
```

## Ключевые файлы и роли
* `vpc.tf` — правила группы безопасности для веб-доступа к мониторингу и внутреннего сбора метрик.
* `ansible.cfg` — конфигурация путей к ролям (`roles_path = roles`).
* `playbooks/monitoring.yml` — плейбук развёртывания стека мониторинга (`victoria_metrics` + `grafana`).
* `roles/victoria_metrics/` — установка VictoriaMetrics и `vmctl`, настройка `consul_sd_configs` (`scrape_interval: 90s`), запуск Blackbox Exporter и регистрация в Consul.
* `roles/grafana/` — запуск Grafana, автопровижининг источника данных VictoriaMetrics и JSON-дашбордов, регистрация в Consul и настройка доменов в Nginx.
