# infra/outputs.tf
# Выходные переменные для инфраструктуры на чистом OpenStack

output "consul_servers_private_ips" {
  value       = openstack_compute_instance_v2.consul_server[*].network[*].fixed_ip_v4
  description = "Внутренние IP-адреса трех серверов Consul-кластера"
}
