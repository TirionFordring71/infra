# infra/provider.tf
# Финальная очищенная конфигурация OpenStack-совместимого провайдера для Cloud.ru Evolution

terraform {
  required_providers {
    openstack = {
      source  = "terraform-provider-openstack/openstack"
      version = "~> 1.53.0"
    }
  }
  required_version = ">= 1.0.0"
}

provider "openstack" {
  auth_url    = "https://iam.ru-moscow-1.hc.sbercloud.ru/v3"
  tenant_id   = "edc0ccd2-6353-4f28-aba9-04921f3c63e3" # Наш UUID проекта
  user_name   = var.cloud_ru_access_key                 # Наш Key ID (логин)
  password    = var.cloud_ru_secret_key                 # Наш Secret Key (пароль)

# Указываем домен именно на уровне проекта, чтобы сетевой клиент Neutron не улетал в ошибку
  project_domain_id   = "Default" 
  user_domain_id      = "Default"
  
  region              = "ru-moscow-1"
}  