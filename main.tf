locals {
  image_key = "images/cloud.svg"
  image_url = "https://${yandex_storage_bucket.images.bucket}.storage.yandexcloud.net/${yandex_storage_object.cloud_image.key}"

  web_page = <<-HTML
    <!doctype html>
    <html lang="ru">
      <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Yandex Cloud LAMP Instance Group</title>
        <style>
          body { margin: 0; min-height: 100vh; display: grid; place-items: center; font-family: sans-serif; background: #f3f6fb; color: #172033; }
          main { width: min(760px, 88vw); padding: 2rem; text-align: center; background: white; border-radius: 18px; box-shadow: 0 12px 40px #17203320; }
          img { max-width: 100%; height: auto; border-radius: 12px; }
        </style>
      </head>
      <body>
        <main>
          <h1>Работает LAMP Instance Group</h1>
          <p>Изображение ниже загружено из публичного бакета Object Storage.</p>
          <a href="${local.image_url}" target="_blank" rel="noopener">
            <img src="${local.image_url}" alt="Yandex Cloud">
          </a>
        </main>
      </body>
    </html>
  HTML

  cloud_init = <<-YAML
    #cloud-config
    write_files:
      - path: /var/www/html/index.html
        permissions: '0644'
        owner: root:root
        encoding: b64
        content: ${base64encode(local.web_page)}
      - path: /var/www/html/health
        permissions: '0644'
        owner: root:root
        content: "ok\n"
    runcmd:
      - [ sh, -c, "systemctl enable --now apache2 || systemctl enable --now httpd" ]
  YAML
}

resource "yandex_iam_service_account" "infrastructure" {
  name        = "lamp-instance-group-sa"
  description = "Manages the instance group, load balancer target group and Object Storage bucket."
}

resource "yandex_resourcemanager_folder_iam_member" "infrastructure_roles" {
  for_each = toset([
    "compute.editor",
    "load-balancer.editor",
    "storage.editor",
  ])

  folder_id = var.folder_id
  role      = each.value
  member    = "serviceAccount:${yandex_iam_service_account.infrastructure.id}"
}

# IAM bindings may take some time to propagate after the API reports success.
# Without this delay Instance Groups can start creating VMs with stale permissions.
resource "time_sleep" "wait_for_iam" {
  depends_on = [yandex_resourcemanager_folder_iam_member.infrastructure_roles]

  create_duration = "60s"
}

resource "yandex_iam_service_account_static_access_key" "storage" {
  service_account_id = yandex_iam_service_account.infrastructure.id
  description        = "S3 credentials managed by Terraform for the assignment bucket."

  depends_on = [yandex_resourcemanager_folder_iam_member.infrastructure_roles]
}

resource "yandex_storage_bucket" "images" {
  bucket     = var.bucket_name
  access_key = yandex_iam_service_account_static_access_key.storage.access_key
  secret_key = yandex_iam_service_account_static_access_key.storage.secret_key

  max_size = 1073741824

  anonymous_access_flags {
    read        = true
    list        = false
    config_read = false
  }
}

resource "yandex_storage_object" "cloud_image" {
  bucket       = yandex_storage_bucket.images.bucket
  access_key   = yandex_iam_service_account_static_access_key.storage.access_key
  secret_key   = yandex_iam_service_account_static_access_key.storage.secret_key
  key          = local.image_key
  source       = "${path.module}/img/cloud.svg"
  content_type = "image/svg+xml"
  acl          = "public-read"
}

resource "yandex_vpc_network" "lamp" {
  name = "lamp-network"
}

resource "yandex_vpc_subnet" "public" {
  name           = "lamp-public-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.lamp.id
  v4_cidr_blocks = [var.public_subnet_cidr]
}

resource "yandex_vpc_security_group" "lamp" {
  name       = "lamp-web-sg"
  network_id = yandex_vpc_network.lamp.id

  ingress {
    protocol       = "TCP"
    description    = "HTTP from the internet and NLB health checks"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol       = "TCP"
    description    = "SSH for administration"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 22
  }

  egress {
    protocol       = "ANY"
    description    = "Allow all outbound traffic"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "yandex_compute_instance_group" "lamp" {
  name               = "lamp-instance-group"
  folder_id          = var.folder_id
  service_account_id = yandex_iam_service_account.infrastructure.id

  instance_template {
    name        = "lamp-{instance.index}"
    hostname    = "lamp-{instance.index}"
    platform_id = "standard-v3"

    resources {
      cores         = var.vm_cores
      memory        = var.vm_memory
      core_fraction = var.vm_core_fraction
    }

    boot_disk {
      mode = "READ_WRITE"

      initialize_params {
        image_id = var.lamp_image_id
        size     = 15
        type     = "network-hdd"
      }
    }

    network_interface {
      network_id         = yandex_vpc_network.lamp.id
      subnet_ids         = [yandex_vpc_subnet.public.id]
      security_group_ids = [yandex_vpc_security_group.lamp.id]
    }

    metadata = {
      user-data = local.cloud_init
      ssh-keys  = "${var.ssh_user}:${file(var.ssh_public_key_path)}"
    }

    metadata_options {
      gce_http_endpoint = 1
      gce_http_token    = 2
    }
  }

  scale_policy {
    fixed_scale {
      size = 3
    }
  }

  allocation_policy {
    zones = [var.zone]
  }

  deploy_policy {
    max_unavailable  = 1
    max_creating     = 3
    max_expansion    = 1
    max_deleting     = 1
    startup_duration = 60
    strategy         = "proactive"
  }

  health_check {
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3

    http_options {
      port = 80
      path = "/health"
    }
  }

  load_balancer {
    target_group_name        = "lamp-target-group"
    target_group_description = "Targets managed by the LAMP instance group"
  }

  depends_on = [
    time_sleep.wait_for_iam,
    yandex_storage_object.cloud_image,
  ]
}

resource "yandex_lb_network_load_balancer" "lamp" {
  name = "lamp-network-load-balancer"
  type = "external"

  listener {
    name        = "http"
    port        = 80
    target_port = 80
    protocol    = "tcp"

    external_address_spec {
      ip_version = "ipv4"
    }
  }

  attached_target_group {
    target_group_id = yandex_compute_instance_group.lamp.load_balancer[0].target_group_id

    healthcheck {
      name                = "http-health"
      interval            = 10
      timeout             = 5
      healthy_threshold   = 2
      unhealthy_threshold = 3

      http_options {
        port = 80
        path = "/health"
      }
    }
  }
}
