#!/bin/bash
# ==============================================================================
# СКРИПТ АВТОМАТИЧЕСКОЙ ИНИЦИАЛИЗАЦИИ СЕРВЕРА CONSUL В DOCKER
# ==============================================================================

# 1. Обновляем кэш пакетов ОС и устанавливаем базовые утилиты
apt-get update -y
apt-get install -y curl aptitude dynamic-map local

# 2. Устанавливаем официальный Docker Engine
curl -fsSL https://docker.com -o get-docker.sh
sh get-docker.sh
systemctl enable docker
systemctl start docker

# 3. Создаем локальные директории для персистентного хранения данных Consul
mkdir -p /etc/consul.d
mkdir -p /var/lib/consul

# 4. Получаем внутренний IP-адрес текущей виртуальной машины (eth0)
PRIVATE_IP=$(hostname -I | awk '{print $1}')

# 5. Запуск официального контейнера HashiCorp Consul в режиме сервера
# Переменные ${server_index} и ${cluster_ips} будут автоматически внедрены силами Terraform templatefile
docker run -d \
  --name consul-server-${server_index} \
  --restart always \
  --net host \
  -v /var/lib/consul:/consul/data \
  -v /etc/consul.d:/consul/config \
  hashicorp/consul:1.15 \
  agent -server \
    -node=consul-server-${server_index} \
    -bind=$PRIVATE_IP \
    -client=0.0.0.0 \
    -bootstrap-expect=3 \
    -retry-join=10.0.0.11 \
    -retry-join=10.0.0.12 \
    -retry-join=10.0.0.13 \
    -ui
