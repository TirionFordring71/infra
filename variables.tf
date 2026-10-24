# infra/variables.tf
# Конфигурация переменных для Cloud.ru Advanced (SberCloud)

variable "cloud_ru_access_key" {
  type        = string
  description = "Cloud.ru Evolution Access Key ID (Key ID)"
}

variable "cloud_ru_secret_key" {
  type        = string
  description = "Cloud.ru Evolution Secret Access Key (Key Secret)"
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
