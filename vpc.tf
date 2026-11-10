# infra/vpc.tf
# Связывание с существующей сетью "C_and_S" и подсетью на чистом OpenStack

# 1. Запрос данных о существующей виртуальной сети (VPC)
data "openstack_networking_network_v2" "existing_vpc" {
  name = "C_and_S"
}

# 2. Запрос данных о существующей подсети
data "openstack_networking_subnet_v2" "existing_subnet" {
  name       = "C_and_S_ru.AZ-3"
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

# Правило 2: Consul Web UI и HTTP API (8500)
resource "openstack_networking_secgroup_rule_v2" "rule_consul_ui_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 8500
  port_range_max    = 8500
  remote_ip_prefix  = "0.0.0.0/0"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}

# Правило 3: RPC-сервер (8300) для внутренней синхронизации Raft
resource "openstack_networking_secgroup_rule_v2" "rule_consul_raft_ingress" {
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 8300
  port_range_max    = 8300
  # ИСПРАВЛЕНО: Доступ ограничен внутренней подсетью кластера по требованию безопасности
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
  # ИСПРАВЛЕНО: Доступ ограничен внутренней подсетью кластера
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
  # ИСПРАВЛЕНО: Доступ ограничен внутренней подсетью кластера
  remote_ip_prefix  = "10.0.0.0/24"
  security_group_id = openstack_networking_secgroup_v2.sg_consul_hardened.id
}
