terraform {
  required_version = ">= 1.5.0"

  required_providers {
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13.0"
    }

    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.180.0"
    }
  }
}
