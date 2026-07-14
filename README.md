# Yandex Cloud: Object Storage, Instance Group и Network Load Balancer

Домашнее задание разворачивает отказоустойчивую веб-страницу в Yandex Cloud с помощью Terraform.

## Что создано

- публичный бакет Object Storage `anton-130726-kdlnk9ek`;
- файл изображения `images/cloud.svg`, доступный из интернета;
- VPC и публичная подсеть `192.168.10.0/24`;
- Instance Group фиксированного размера из трёх ВМ;
- LAMP-образ `fd827b91d99psvq5fjit`;
- стартовая веб-страница, созданная через `user-data`;
- HTTP-проверка состояния ВМ по адресу `/health`;
- целевая группа и внешний Network Load Balancer на порту `80`;
- автоматическое восстановление группы после удаления ВМ.

ВМ не имеют индивидуальных внешних IP-адресов. Входящий HTTP-трафик поступает через внешний Network Load Balancer на внутренние IP-адреса ВМ.

Дополнительная часть с Application Load Balancer не выполнялась.

## Terraform-манифесты

- [Основные ресурсы](./main.tf)
- [Входные переменные](./variables.tf)
- [Выходные значения](./outputs.tf)
- [Настройка провайдера](./providers.tf)
- [Версии Terraform и провайдеров](./versions.tf)
- [Пример значений переменных](./terraform.tfvars.example)
- [Исходное изображение](./img/cloud.svg)

Файл `terraform.tfvars`, IAM-токены, статические ключи и Terraform state в репозиторий не добавляются.

## Подготовка

Создать файл переменных:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Указать `cloud_id`, `folder_id`, глобально уникальное `bucket_name` и путь к публичному SSH-ключу.

IAM-токен действует не более 12 часов. Перед запуском Terraform необходимо настроить профиль и экспортировать актуальные данные:

```bash
unset YC_TOKEN YC_CLOUD_ID YC_FOLDER_ID
yc init
export YC_TOKEN="$(yc iam create-token)"
export YC_CLOUD_ID="$(yc config get cloud-id)"
export YC_FOLDER_ID="$(yc config get folder-id)"
```

## Развёртывание

```bash
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

Выходные значения созданной инфраструктуры:

```bash
terraform output
```

![Выходные значения Terraform](./img/01-terraform-outputs.png)

## Проверка Object Storage

Публичный доступ к изображению проверен командой:

```bash
curl -I "$(terraform output -raw image_url)"
```

Сервис возвращает HTTP-код `200` и тип содержимого `image/svg+xml`.

![Проверка публичного изображения](./img/02-public-image.png)

Изображение также открывается напрямую из Object Storage в браузере:

![Изображение в браузере](./img/03-image-in-browser.png)

## Проверка Instance Group

Список ВМ получен командой:

```bash
yc compute instance-group list-instances lamp-instance-group
```

Группа содержит три ВМ: `lamp-1`, `lamp-2` и `lamp-3`. Все экземпляры находятся в состоянии `RUNNING_ACTUAL`.

![Группа из трёх ВМ](./img/04-instance-group.png)

## Проверка Network Load Balancer

Состояние целей балансировщика проверено командой:

```bash
yc load-balancer network-load-balancer target-states \
  lamp-network-load-balancer \
  --target-group-id "$(terraform output -raw target_group_id)"
```

Все три цели прошли HTTP health check и имеют состояние `HEALTHY`.

![Здоровые цели балансировщика](./img/05-nlb-healthy-targets.png)

## Проверка веб-страницы

Адрес страницы выводится командой:

```bash
terraform output -raw website_url
```

Страница открывается через внешний IP Network Load Balancer и отображает изображение из Object Storage.

![Веб-страница через Network Load Balancer](./img/06-website-through-nlb.png)

## Проверка отказоустойчивости

Во время эксперимента выполнялась непрерывная проверка сайта:

```bash
WEBSITE_URL="$(terraform output -raw website_url)"

while true; do
  date '+%H:%M:%S'
  curl -fsS -o /dev/null -w 'HTTP %{http_code}\n' "$WEBSITE_URL"
  sleep 2
done
```

Одна из ВМ была удалена вручную:

```bash
INSTANCE_ID="$(terraform output -json instance_ids | jq -r '.[0]')"
yc compute instance delete --id "$INSTANCE_ID"
```

Во время удаления ВМ сайт продолжал возвращать `HTTP 200`, поскольку балансировщик направлял запросы на оставшиеся работоспособные экземпляры.

![Удаление ВМ без прерывания работы сайта](./img/07-vm-deleted-site-available.png)

Instance Group автоматически обнаружила отсутствие экземпляра, создала новую ВМ и восстановила фиксированный размер группы до трёх машин.

![Восстановленная Instance Group](./img/08-instance-group-recovered.png)

После восстановления все три цели Network Load Balancer снова находятся в состоянии `HEALTHY`.

![Цели балансировщика после восстановления](./img/09-nlb-recovered-targets.png)

## Результат

Основная часть задания выполнена:

- изображение размещено в публичном бакете Object Storage;
- группа содержит три LAMP-ВМ в публичной подсети;
- стартовая страница создаётся через `user-data` и содержит изображение из бакета;
- настроены проверки состояния Instance Group и Network Load Balancer;
- страница доступна через внешний сетевой балансировщик;
- удаление одной ВМ не прерывает работу сайта;
- Instance Group автоматически восстанавливает требуемое количество ВМ.

## Удаление инфраструктуры

```bash
terraform destroy
```
