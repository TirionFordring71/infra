# Запрашиваем данные о нашей реальной рабочей подсети из облака Яндекса
data "yandex_vpc_subnet" "existing_subnet_a" {
  name = "skillbox-devops-subnet2"
}
