terraform {
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.100.0"
    }
  }
  required_version = ">= 1.0.0"
}

provider "yandex" {
  # Вместо капризного токена указываем путь к нашему постоянному JSON-файлу
  service_account_key_file = "${path.module}/key.json"
  
  cloud_id                 = var.yc_cloud_id
  folder_id                = var.yc_folder_id
  zone                     = var.yc_zone
}
