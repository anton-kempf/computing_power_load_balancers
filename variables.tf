variable "yc_token" {
  description = "Yandex Cloud IAM token. It can be omitted when YC CLI or environment authentication is configured."
  type        = string
  sensitive   = true
  default     = null
}

variable "cloud_id" {
  description = "Yandex Cloud cloud ID."
  type        = string
}

variable "folder_id" {
  description = "Yandex Cloud folder ID."
  type        = string
}

variable "zone" {
  description = "Availability zone for the subnet and instance group."
  type        = string
  default     = "ru-central1-a"
}

variable "bucket_name" {
  description = "Globally unique Object Storage bucket name, for example student-name-20260713."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must contain 3-63 lowercase Latin letters, digits, dots or hyphens and start/end with a letter or digit."
  }
}

variable "public_subnet_cidr" {
  description = "CIDR block of the public subnet."
  type        = string
  default     = "192.168.10.0/24"
}

variable "lamp_image_id" {
  description = "Yandex Cloud Marketplace LAMP image ID from the assignment."
  type        = string
  default     = "fd827b91d99psvq5fjit"
}

variable "ssh_user" {
  description = "Linux username used in SSH metadata."
  type        = string
  default     = "ubuntu"
}

variable "ssh_public_key_path" {
  description = "Path to an SSH public key."
  type        = string
}

variable "vm_cores" {
  description = "Number of vCPU cores per VM."
  type        = number
  default     = 2
}

variable "vm_memory" {
  description = "RAM in GB per VM."
  type        = number
  default     = 2
}

variable "vm_core_fraction" {
  description = "Guaranteed vCPU share in percent."
  type        = number
  default     = 20
}
