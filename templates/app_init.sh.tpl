#!/bin/bash
set -e

echo "=== STARTING APPLICATION NODE INITIALIZATION ==="

# Обновление кэша пакетов и установка базовых утилит
apt-get update -y
apt-get install -y ca-certificates curl gnupg jq

# Добавление официального GPG-ключа Docker и стабильного репозитория
mkdir -p /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null

# Установка и запуск Docker
apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io
systemctl enable docker
systemctl start docker

echo "=== DOCKER INSTALLED AND RUNNING ==="
echo "=== STARTING PROMETHEUS NODE EXPORTER ==="

# Запуск контейнера Node Exporter со сквозным доступом к метрикам хоста
docker run -d \
  --name node-exporter \
  --restart always \
  --net=host \
  -v "/proc:/host/proc:ro" \
  -v "/sys:/host/sys:ro" \
  -v "/:/rootfs:ro" \
  prom/node-exporter:v1.6.1 \
  --path.procfs=/host/proc \
  --path.sysfs=/host/sys \
  --collector.filesystem.mount-points-exclude="^/(sys|proc|dev|host|etc)($|/)"

echo "=== NODE EXPORTER IS RUNNING ==="
echo "=== STARTING LOCAL CONSUL AGENT AND REGISTERING SERVICES ==="

# Получение локального IP-адреса виртуальной машины в сети VPC
LOCAL_IP=$(hostname -I | awk '{print $1}')

# Создание директории для конфигурации Consul агента
mkdir -p /etc/consul.d

# Конфигурация для регистрации Node Exporter как сервиса
cat <<EOF > /etc/consul.d/node-exporter.json
{
  "service": {
    "name": "node-exporter",
    "tags": ["monitoring", "production"],
    "port": 9100,
    "address": "$${LOCAL_IP}",
    "check": {
      "http": "http://localhost:9100/metrics",
      "interval": "10s",
      "timeout": "2s"
    }
  }
}
EOF

# Конфигурация для регистрации Tornado-приложения в Consul
cat <<EOF > /etc/consul.d/tornado-app.json
{
  "service": {
    "name": "tornado-app",
    "tags": ["web", "production"],
    "port": 8888,
    "address": "$${LOCAL_IP}",
    "check": {
      "http": "http://localhost:8888/",
      "interval": "10s",
      "timeout": "2s"
    }
  }
}
EOF

# Запуск локального контейнера Consul в режиме клиента
docker run -d \
  --name consul-agent \
  --restart always \
  --net=host \
  -v /etc/consul.d:/consul/config \
  hashicorp/consul:1.15 agent \
  -bind=$${LOCAL_IP} \
  -retry-join=10.0.0.11 \
  -data-dir=/consul/data

# Ожидаем инициализации локального агента и синхронизации с кластером
sleep 5

echo "=== FETCHING RELEASE VERSION FROM CONSUL KV ==="

# Запрос актуальной версии релиза из распределённого хранилища Consul KV
CONSUL_API="http://127.0.0"
APP_VERSION=$(curl -sf "$CONSUL_API?raw" || echo "v1.0.0")

if [ -z "$APP_VERSION" ]; then
  echo "Ключ release_version в Consul KV пуст, используется версия по умолчанию: v1.0.0"
  APP_VERSION="v1.0.0"
else
  echo "Получена актуальная версия релиза из Consul KV: $APP_VERSION"
fi

echo "=== STARTING TORNADO APPLICATION ($APP_VERSION) ==="

# Запуск контейнера приложения с версией, полученной из Consul KV
docker run -d \
  --name tornado-app \
  --restart always \
  --net=host \
  cr.cloud.ru/artur_shliummer/tornado-blog:$APP_VERSION

echo "=== INITIALIZATION COMPLETED ==="
