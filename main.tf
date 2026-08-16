# 1. Запрос официального образа Ubuntu 22.04 LTS из маркетплейса Yandex Cloud
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# 2. Создание двух прерываемых виртуальных машин (нод) со статическими IP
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
    
    # Привязка статических публичных IP-адресов согласно индексу инстанса
    nat_ip_address = count.index == 0 ? "111.88.248.213" : "158.160.57.231"
  }

  metadata = {
    ssh-keys = "ubuntu:${file("~/.ssh/id_rsa.pub")}"
  }
}

# 3. Создание целевой группу балансировщика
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

# 4. Создание сетевого балансировщика (Network Load Balancer) со статическим IP
resource "yandex_lb_network_load_balancer" "insta_lb" {
  name        = "insta-helper-balancer"
  description = "Облачный балансировщик для распределения трафика"

  listener {
    name        = "http-listener"
    port        = 80
    target_port = 8080
    external_address_spec {
      ip_version = "ipv4"
      address    = "51.250.77.185" # Выделенный статический IP-адрес балансировщика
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
