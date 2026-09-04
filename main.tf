# ==============================================================================
# БАЗОВЫЕ ИСТОЧНИКИ ДАННЫХ YANDEX CLOUD
# ==============================================================================

# 1. Запрос официального образа Ubuntu 22.04 LTS из маркетплейса Yandex Cloud
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# ==============================================================================
# ТЕСТОВОЕ ОКРУЖЕНИЕ (UAT / ТЗ-3)
# ==============================================================================

# 1. Создание двух прерываемых виртуальных машин (нод) тест-контура UAT
resource "yandex_compute_instance" "insta_node" {
  count       = 2
  name        = "insta-app-test-${count.index}"
  zone        = var.yc_zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = "fd8548a3jsnsqvdksljd" # Зафиксированный базовый образ
      size     = 15
      type     = "network-hdd"
    }
  }

  scheduling_policy {
    preemptible = true
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.existing_subnet_a.id
    nat       = true

    # Жесткая фиксация оригинальных статических IP-адресов тест-контура UAT
    nat_ip_address = count.index == 0 ? "111.88.248.213" : "158.160.57.231"
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_rsa.pub")}"
  }
}

# 2. Создание целевой группы балансировщика для тест-контура
resource "yandex_lb_target_group" "insta_tg" {
  name        = "insta-helper-target-group"
  description = "Целевая группа из двух тестовых нод для InstaHelper"

  dynamic "target" {
    for_each = yandex_compute_instance.insta_node
    content {
      subnet_id = data.yandex_vpc_subnet.existing_subnet_a.id
      address   = target.value.network_interface.0.ip_address
    }
  }
}

# 3. Создание сетевого балансировщика трафика для тест-контура UAT
resource "yandex_lb_network_load_balancer" "insta_lb" {
  name        = "insta-helper-balancer"
  description = "Облачный балансировщик для распределения тестового трафика"

  listener {
    name        = "http-listener"
    port        = 80
    target_port = 8080
    external_address_spec {
      ip_version = "ipv4"
      address    = "51.250.77.185" # Наш выделенный статический IP балансировщика
    }
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.insta_tg.id

    healthcheck {
      name                = "http-healthcheck"
      interval            = 10
      timeout             = 3
      healthy_threshold   = 2
      unhealthy_threshold = 3
      http_options {
        port = 8080
        path = "/health"
      }
    }
  }
}

# ==============================================================================
# ПРОДАКШЕН-ОКРУЖЕНИЕ (ТЗ-4)
# ==============================================================================

# 1. Автоматический запрос статического публичного IP для продакшен-балансировщика
resource "yandex_vpc_address" "prod_balancer_ip" {
  name = "insta-helper-prod-balancer-ip"
  external_ipv4_address {
    zone_id = var.yc_zone
  }
}

# 2. Создание двух продакшен виртуальных машин (нод)
resource "yandex_compute_instance" "prod_node" {
  count       = var.prod_instance_count
  name        = "insta-app-${var.prod_env_name}-${count.index}"
  zone        = var.yc_zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15
      type     = "network-hdd"
    }
  }

  scheduling_policy {
    preemptible = true
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.existing_subnet_a.id
    nat       = true 

    # Прод-1 держим на проверенном IP, а для Прод-0 убираем конфликтную статику
    nat_ip_address = count.index == 0 ? null : "89.169.152.122"
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_rsa.pub")}"
  }
}

# 3. Создание целевой группы балансировщика для продакшена
resource "yandex_lb_target_group" "prod_tg" {
  name        = "insta-helper-prod-target-group"
  description = "Целевая группа из двух продакшен нод для InstaHelper"

  dynamic "target" {
    for_each = yandex_compute_instance.prod_node
    content {
      subnet_id = data.yandex_vpc_subnet.existing_subnet_a.id
      address   = target.value.network_interface.0.ip_address
    }
  }
}

# 4. Создание сетевого балансировщика (Network Load Balancer) продакшена
resource "yandex_lb_network_load_balancer" "prod_lb" {
  name        = "insta-helper-prod-balancer"
  description = "Облачный продакшен балансировщик трафика"

  listener {
    name        = "http-listener"
    port        = 80
    target_port = 8080
    external_address_spec {
      ip_version = "ipv4"
      address    = yandex_vpc_address.prod_balancer_ip.external_ipv4_address[0].address
    }
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.prod_tg.id

    healthcheck {
      name                = "http-healthcheck"
      interval            = 10
      timeout             = 3
      healthy_threshold   = 2
      unhealthy_threshold = 3
      http_options {
        port = 8080
        path = "/health"
      }
    }
  }
}

# ==============================================================================
# ТЗ-5: ВЫДЕЛЕННЫЙ СЕРВЕР ЛОГИРОВАНИЯ (EFK-СТЕК)
# ==============================================================================
resource "yandex_compute_instance" "insta_logging_server" {
  name        = "insta-logging-server"
  hostname    = "insta-logging-server"
  platform_id = "standard-v3" # Использование стабильной платформы третьего поколения
  zone        = "ru-central1-a"

  resources {
    cores         = 4
    memory        = 8
    core_fraction = 100 # Гарантированная 100% мощность vCPU для стабильной работы JVM
  }

  boot_disk {
    initialize_params {
      image_id = "fd8548a3jsnsqvdksljd" # Тот самый эталонный ID Ubuntu, который спас от 0 destroy!
      type     = "network-ssd"         # Быстрый SSD для оперативного поиска и индексации логов
      size     = 50                    # Стартовый объем диска в Гб (с возможностью расширения до терабайт)
    }
  }

  network_interface {
    subnet_id = data.yandex_vpc_subnet.existing_subnet_a.id
    nat       = true
  }

  metadata = {
    # Автоматический проброс беспарольного крипто-ключа ED25519
    ssh-keys = "ubuntu:${file("~/.ssh/id_rsa.pub")}"
  }
}
