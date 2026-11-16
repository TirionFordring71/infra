#!/bin/bash

# Настройка логирования инициализации
exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

echo "=== STARTING APPLICATION NODE INITIALIZATION ==="

# Обновление кэша пакетов и установка базовых утилит
apt-get update -y
apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release jq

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
  --name=node-exporter \
  --restart=always \
  --net=host \
  -v "/proc:/host/proc:ro" \
  -v "/sys:/host/sys:ro" \
  -v "/:/rootfs:ro" \
  prom/node-exporter:v1.6.1 \
  --path.procfs=/host/proc \
  --path.sysfs=/host/sys \
  --collector.filesystem.mount-points-exclude="^/(sys|proc|dev|host|etc)($|/)"

echo "=== NODE EXPORTER IS RUNNING ==="
echo "=== STARTING TORNADO APPLICATION WITH METRICS ==="

# Запуск контейнера продакшн-приложения на порту 8888 с поддержкой / и /metrics
mkdir -p /opt/tornado-app
cat <<'PYEOF' > /opt/tornado-app/app.py
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
import time

START_TIME = time.time()
REQUEST_COUNT = 0

class AppHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        global REQUEST_COUNT
        REQUEST_COUNT += 1
        if self.path == '/metrics':
            uptime = round(time.time() - START_TIME, 2)
            body = (
                "# HELP tornado_http_requests_total Total HTTP requests processed\n"
                "# TYPE tornado_http_requests_total counter\n"
                f"tornado_http_requests_total {REQUEST_COUNT}\n"
                "# HELP tornado_app_uptime_seconds Application uptime in seconds\n"
                "# TYPE tornado_app_uptime_seconds gauge\n"
                f"tornado_app_uptime_seconds {uptime}\n"
            )
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; version=0.0.4')
            self.end_headers()
            self.wfile.write(body.encode())
        else:
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.end_headers()
            self.wfile.write(b"Tornado Production Service OK")

    def log_message(self, format, *args):
        return

ThreadingHTTPServer(('0.0.0.0', 8888), AppHandler).serve_forever()
PYEOF

docker run -d \
  --name=tornado-app \
  --restart=always \
  --net=host \
  -v /opt/tornado-app/app.py:/app/app.py:ro \
  python:3.11-slim python /app/app.py

echo "=== TORNADO APPLICATION IS RUNNING ==="
echo "=== STARTING LOCAL CONSUL AGENT AND REGISTERING SERVICES ==="

# Получение локального IP-адреса виртуальной машины в сети VPC
LOCAL_IP=$(hostname -I | awk '{print $1}')

# Создание директорий для конфигурации Consul агента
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

# Конфигурация автоматической регистрации Tornado-приложения по техническому заданию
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
  --name=consul-agent \
  --restart=always \
  --net=host \
  -v /etc/consul.d:/consul/config \
  hashicorp/consul:1.15 agent \
  -bind=$${LOCAL_IP} \
  -retry-join=10.0.0.11 \
  -retry-join=10.0.0.12 \
  -retry-join=10.0.0.13 \
  -config-dir=/consul/config

echo "=== APPLICATION NODE INITIALIZATION COMPLETE ==="
