# 1. Запрашиваем официальный образ Ubuntu 22.04 LTS из маркетплейса Яндекса
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# 2. Создаем две прерываемые виртуальные машины (ноды)
resource "yandex_compute_instance" "insta_node" {
  count       = 2
  name        = "insta-node-${count.index}"
  zone        = var.yc_zone
  platform_id = "standard-v3" # Самая экономичная платформа Intel Ice Lake

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20 # Экономим грант: гарантированная доля CPU 20%
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15 # 15 ГБ под систему и Docker-кэш
      type     = "network-hdd"
    }
  }

  scheduling_policy {
    preemptible = true # ТЗ: Жесткое требование экономии, машины прерываемые
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.insta_subnet_a.id
    nat       = true # Включаем публичный IP, чтобы Ansible мог достучаться
  }

  metadata = {
    # Указываем пользователя ubuntu и берем твой ключ из домашней папки Windows
    ssh-keys = "ubuntu:${file("~/.ssh/id_rsa.pub")}"
  }
}

# 3. Создаем целевую группу балансировщика, куда автоматически входят наши ноды
resource "yandex_lb_target_group" "insta_tg" {
  name        = "insta-helper-target-group"
  description = "Целевая группа из двух тестовых нод для InstaHelper"

  dynamic "target" {
    for_each = yandex_compute_instance.insta_node
    content {
      subnet_id = yandex_vpc_subnet.insta_subnet_a.id
      address   = target.value.network_interface.0.ip_address # Внутренний IP ноды
    }
  }
}

# 4. Создаем сетевой балансировщик (Network Load Balancer)
resource "yandex_lb_network_load_balancer" "insta_lb" {
  name        = "insta-helper-balancer"
  description = "Облачный балансировщик для распределения трафика"

  listener {
    name        = "http-listener"
    port        = 80 # Принимаем стандартный веб-трафик из интернета
    target_port = 8080 # ТЗ: Перенаправляем его на порт приложения внутри нод
    external_address_spec {
      ip_version = "ipv4"
    }
  }

  attached_target_group {
    target_group_id = yandex_lb_target_group.insta_tg.id

    # ИСПРАВЛЕНО: Полное соответствие спецификации Yandex Cloud
    healthcheck {
      name                = "http-healthcheck"
      interval            = 10 # Проверяем каждые 10 секунд
      timeout             = 3  # Ждем ответ 3 секунды
      healthy_threshold   = 2  # 2 успешных ответа — нода «жива»
      unhealthy_threshold = 3  # 3 ошибки — нода «умерла»
      
      # Вот этот подблок обязателен для HTTP-проверок в Яндексе
      http_options {
        port = 8080
        path = "/health" # ТЗ: Специальный эндпоинт приложения для проверки живучести
      }
    }
  }
}
