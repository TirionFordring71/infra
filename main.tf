# 1. Запрашиваем официальный образ Ubuntu 22.04 LTS из маркетплейса Яндекса
data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# 2. Создаем две прерываемые виртуальные машины
resource "yandex_compute_instance" "insta_node" {
  count       = 2
  name        = "insta-node-${count.index}"
  zone        = var.yc_zone
  platform_id = "standard-v3" # Самая экономичная актуальная платформа Intel Ice Lake

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20 # Экономим грант: гарантированная доля CPU 20%
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15 # 15 ГБ под систему и Docker-кэш хватит с головой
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
