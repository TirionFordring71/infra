# infra/consul.tf
# Финальная конфигурация 3-х нод кластера Consul и продакшн-серверов на чистом OpenStack

# =============================================================================
# 1. КЛАССТЕР СЕРВЕРОВ CONSUL (3 НОДЫ)
# =============================================================================
resource "openstack_compute_instance_v2" "consul_server" {
  count           = 3
  name            = "consul-server-${count.index + 1}"
  image_name      = "Ubuntu 22.04"
  flavor_name     = "s6.large.2"  # Наш проверенный сберовский флейвор: 2 vCPU, 4 GB RAM
  key_pair        = openstack_compute_keypair_v2.anubis_key.name
  security_groups = [openstack_networking_secgroup_v2.sg_consul_hardened.name]

  block_device {
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "SSD"
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid        = data.openstack_networking_subnet_v2.existing_subnet.id
    fixed_ip_v4 = "10.0.0.${11 + count.index}" # Статика: 10.0.0.11, 10.0.0.12, 10.0.0.13
  }

  user_data = templatefile("${path.module}/templates/consul_init.sh.tpl", {
    server_index = count.index + 1
    cluster_ips  = "[\"10.0.0.11\", \"10.0.0.12\", \"10.0.0.13\"]"
  })
}

# =============================================================================
# 2. ПУЛ ПРОДАКШН-СЕРВЕРОВ ПРИЛОЖЕНИЙ (2 НОДЫ) С АВТОИНИЦИАЛИЗАЦИЕЙ СЛУЖБ
# =============================================================================
resource "openstack_compute_instance_v2" "app_nodes" {
  count           = 2
  name            = "app-server-${count.index + 1}"
  image_name      = "Ubuntu 22.04"
  flavor_name     = "s6.large.2"
  key_pair        = openstack_compute_keypair_v2.anubis_key.name
  security_groups = [openstack_networking_secgroup_v2.sg_consul_hardened.name]

  block_device {
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "SSD"
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid        = data.openstack_networking_subnet_v2.existing_subnet.id
    fixed_ip_v4 = "10.0.0.${21 + count.index}" # Статика: 10.0.0.21, 10.0.0.22
  }

  user_data = templatefile("${path.module}/templates/app_init.sh.tpl", {})
}
