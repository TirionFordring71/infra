# 1. Описываем саму виртуальную сеть (VPC)
resource "yandex_vpc_network" "insta_net" {
  name        = "insta-helper-network"
  description = "Изолированная сеть для тестирования цифрового продукта InstaHelper"
}

# 2. Описываем подсеть внутри этой сети для зоны 'a'
resource "yandex_vpc_subnet" "insta_subnet_a" {
  name           = "insta-helper-subnet-a"
  description    = "Подсеть в зоне ru-central1-a для прерываемых ВМ"
  zone           = var.yc_zone
  network_id     = yandex_vpc_network.insta_net.id
  v4_cidr_blocks = ["192.168.10.0/24"] # Внутренний диапазон на 254 адреса
}
