variable "yc_cloud_id" {
  type        = string
  default     = "b1g6out454t3hrvfrgh0"
  description = "ID облака Hunter из Манифеста 2.1.0"
}

variable "yc_folder_id" {
  type        = string
  default     = "b1ge0k93j15d2qgv2ko2"
  description = "ID каталога skillbox-devops из Манифеста 2.1.0"
}

variable "yc_zone" {
  type        = string
  default     = "ru-central1-a"
  description = "Основная зона доступности в Yandex Cloud для прерываемых машин"
}

variable "prod_instance_count" {
  type        = number
  default     = 2
  description = "Количество нод приложения в продакшен-окружении"
}

variable "prod_env_name" {
  type        = string
  default     = "prod"
  description = "Префикс для ресурсов продакшен-контура"
}
