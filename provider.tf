terraform {
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.100.0" # Используем стабильную и проверенную версию
    }
  }
  required_version = ">= 1.0.0"
}

provider "yandex" {
  # Авторизацию сделаем через Сервисный аккаунт или OAuth-токен
  token     = var.yc_token
  cloud_id  = var.yc_cloud_id
  folder_id = var.yc_folder_id
  zone      = var.yc_zone
}
