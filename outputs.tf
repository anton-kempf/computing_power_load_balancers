output "bucket_name" {
  description = "Object Storage bucket name."
  value       = yandex_storage_bucket.images.bucket
}

output "image_url" {
  description = "Public URL of the image stored in Object Storage."
  value       = local.image_url
}

output "load_balancer_ip" {
  description = "Public IPv4 address of the Network Load Balancer."
  value = one([
    for listener in yandex_lb_network_load_balancer.lamp.listener :
    one(listener.external_address_spec).address if listener.name == "http"
  ])
}

output "website_url" {
  description = "URL of the web page served through the Network Load Balancer."
  value = "http://${one([
    for listener in yandex_lb_network_load_balancer.lamp.listener :
    one(listener.external_address_spec).address if listener.name == "http"
  ])}/"
}

output "instance_ids" {
  description = "IDs of the three instances; useful for the self-healing test."
  value       = yandex_compute_instance_group.lamp.instances[*].instance_id
}

output "instance_internal_ips" {
  description = "Internal IPv4 addresses of the managed instances used by the Network Load Balancer."
  value       = yandex_compute_instance_group.lamp.instances[*].network_interface[0].ip_address
}

output "target_group_id" {
  description = "ID of the Network Load Balancer target group managed by the instance group."
  value       = yandex_compute_instance_group.lamp.load_balancer[0].target_group_id
}
