# Выводим публичный IP-адрес для первой ноды (insta-node-0)
output "insta_node_0_public_ip" {
  value       = yandex_compute_instance.insta_node[0].network_interface[0].nat_ip_address
  description = "Внешний IP-адрес первого тестового сервера"
}

# Выводим публичный IP-адрес для второй ноды (insta-node-1)
output "insta_node_1_public_ip" {
  value       = yandex_compute_instance.insta_node[1].network_interface[0].nat_ip_address
  description = "Внешний IP-адрес второго тестового сервера"
}

# ИСПРАВЛЕНО: Безопасный синьорский вывод IP балансировщика через функцию one()
output "insta_balancer_public_ip" {
  value       = one(one(yandex_lb_network_load_balancer.insta_lb.listener).external_address_spec).address
  description = "Внешний IP-адрес облачного балансировщика для настройки DNS"
}
