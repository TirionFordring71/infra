# infra/main.tf
# Глобальные базовые ресурсы инфраструктуры на чистом OpenStack

# Создаем ключевую пару через новый провайдер
resource "openstack_compute_keypair_v2" "anubis_key" {
  name       = "anubis-final-keypair"
  public_key = file("~/.ssh/id_rsa.pub")
}
