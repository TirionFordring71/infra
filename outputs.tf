output "insta_node_0_public_ip" {
  value       = "111.88.248.213"
  description = "Фиксированный IP первого тестового сервера"
}

output "insta_node_1_public_ip" {
  value       = "158.160.57.231"
  description = "Фиксированный IP второго тестового сервера"
}

output "insta_balancer_public_ip" {
  value       = "51.250.77.185"
  description = "Фиксированный IP облачного балансировщика"
}

# ==============================================================================
# ВЫХОДНЫЕ ПЕРЕМЕННЫЕ ПРОДАКШЕНА (ТЗ-4)
# ==============================================================================

output "prod_node_public_ips" {
  value       = yandex_compute_instance.prod_node[*].network_interface.0.nat_ip_address
  description = "Публичные динамические IP-адреса продакшен-нод приложения"
}

output "prod_balancer_public_ip" {
  value       = yandex_vpc_address.prod_balancer_ip.external_ipv4_address[0].address
  description = "Публичный статический IP-адрес продакшен-балансировщика трафика"
}

# ==============================================================================
# ВЫВОД ДИНАМИЧЕСКОГО IP-АДРЕСА СЕРВЕРА ЛОГИРОВАНИЯ ТЗ-5
# ==============================================================================
output "logging_server_public_ip" {
  description = "Public IP address of the new insta-logging-server"
  value       = yandex_compute_instance.insta_logging_server.network_interface[0].nat_ip_address
}
