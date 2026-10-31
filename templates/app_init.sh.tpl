#!/bin/bash
# =============================================================================
# MASTER APP INITIALIZATION SCRIPT: SILICON & CARBON TANDEM
# ПОДХОД СИНЬОРА: ПОДГОНЯЕМ КОД ПОД ТЕКУЩИЕ МАШИНЫ СБЕРА (No-IaC-Surprises)
# =============================================================================

set -e

echo "=== [1/4] Настройка локального окружения и проверка зависимостей ==="
# Обновляем кэш пакетов аккуратно, без глобального апгрейда системы
apt-get update -y
apt-get install -y curl jq docker.io

# Гарантируем запуск демона Docker
systemctl enable --now docker

echo "=== [1.5/4] Запуск локального Consul-агента и интеграция в кластер ==="
# Запускаем Consul в режиме клиента и автоматически цепляем его к нашему лидеру
docker run -d \
  --name consul-client \
  --restart unless-stopped \
  --net="host" \
  consul:1.15.4 agent \
  -bind=10.0.0.14 \
  -retry-join=10.0.0.11 \
  -data-dir=/consul/data

# Даем агенту пару секунд продышаться и установить связь по Gossip
sleep 5

echo "=== [2/4] Запрос релизной версии из Consul-Лидера (10.0.0.13) ==="
# Точка входа жестко зафиксирована на нашем третьем сервере
CONSUL_API="http://10.0.0.13:8500/v1/kv/release_version"

# Тянем raw-значение версии. Если ключ пуст — ставим дефолтный бейзлайн
APP_VERSION=$(curl -s "$CONSUL_API?raw" || echo "latest")

if [ "$APP_VERSION" = "latest" ] || [ -z "$APP_VERSION" ]; then
    echo "Внимание: Ключ release_version в Consul пуст или недоступен! Используем fallback: latest"
    APP_VERSION="latest"
else
    echo "Успешно перехвачен целевой релиз из Consul KV: $APP_VERSION"
fi

echo "=== [3/4] Управление контейнерным рантаймом Tornado ==="
# Чистим старый контейнер «лапишками», если он существовал
if docker ps -a --format '{{.Names}}' | grep -q '^tornado-app$'; then
    echo "Зачистка старого рантайма приложения..."
    docker stop tornado-app || true
    docker rm tornado-app || true
fi

# Запуск приложения на порту 80 с подстановкой вытащенной версии
echo "Запуск Tornado приложения версии: $APP_VERSION"
docker run -d \
  --name tornado-app \
  --restart unless-stopped \
  -p 80:8080 \
  cr.cloud.ru/artur_shliummer/tornado:$APP_VERSION

echo "=== [4/4] Развертывание и старт Prometheus Node Exporter ==="
# Выполняем пункт 5 требований ТЗ: Node Exporter обязан быть запущен на каждой ноде
if docker ps -a --format '{{.Names}}' | grep -q '^node-exporter$'; then
    docker stop node-exporter || true
    docker rm node-exporter || true
fi

docker run -d \
  --name node-exporter \
  --restart unless-stopped \
  --net="host" \
  --pid="host" \
  -v "/:/host:ro,rslave" \
  prom/node-exporter:latest \
  --path.rootfs=/host

echo "🎉 Инициализация ноды завершена! Продукт запущен, метрики доступны."
