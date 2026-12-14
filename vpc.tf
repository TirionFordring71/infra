# infra/vpc.tf
# Связывание с существующей сетью "C_and_S" и подсетью на чистом OpenStack

# 1. Запрос данных о существующей виртуальной сети (VPC)
data "openstack_networking_network_v2" "existing_vpc" {
  name = "C_and_S"
}

# 2. Запрос данных о существующей подсети
data "openstack_networking_subnet_v2" "existing_subnet" {
  name       = "C_andS_ru.AZ-3"
  network_id = data.openstack_networking_network_v2.existing_vpc.id
}

# 3. Создание новой группы безопасности для Consul-кластера
resource "openstack_networking_secgroup_v2" "sg_consul_hardened" {
  name        = "consul-hardened-sg"
  description = "Hardened security rules for Consul cluster communication and UI"
}

# Правило 1: SSH (22) для удаленного администрирования
resource "openstack_networking_secgroup_rule_v2" "rule_ssh_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 2: Consul Web UI и HTTP API (8500) — ограничено внутренней подсетью (доступ через SSH-туннель)
resource "openstack_networking_secgroup_rule_v2" "rule_consul_ui_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 8500
  port_range_max    = 8500
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 3: RPC-сервер (8300) для внутренней синхронизации Raft
resource "openstack_networking_secgroup_rule_v2" "rule_consul_raft_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 8300
  port_range_max    = 8300
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 4: Serf LAN TCP (8301) для Gossip-протокола
resource "openstack_networking_secgroup_rule_v2" "rule_consul_gossip_tcp_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 8301
  port_range_max    = 8301
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 5: Serf LAN UDP (8301) для Gossip-протокола
resource "openstack_networking_secgroup_rule_v2" "rule_consul_gossip_udp_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "udp"
  port_range_min    = 8301
  port_range_max    = 8301
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 6: HTTP (80) для доступа к веб-интерфейсам мониторинга (VictoriaMetrics / Grafana) по доменам
resource "openstack_networking_secgroup_rule_v2" "rule_http_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 80
  port_range_max    = 80
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 7: HTTPS (443) для защищённого веб-доступа
resource "openstack_networking_secgroup_rule_v2" "rule_https_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 443
  port_range_max    = 443
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 8: Внутренний сбор метрик (Node Exporter 9100, VictoriaMetrics 8428, Tornado App 8888, Grafana 3000)
resource "openstack_networking_secgroup_rule_v2" "rule_monitoring_internal_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 3000
  port_range_max    = 9100
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}
