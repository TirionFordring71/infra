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

# Синьорский маневр: Переменная динамического лимита для симуляции Autoscaling Group
variable "app_server_count" {
  type        = number
  default     = 1
  description = "Текущее количество нод в группе масштабирования серверов приложений"
}

variable "prod_env_name" {
  type        = string
  default     = "prod"
  description = "Префикс для ресурсов продакшен-контура"
}
