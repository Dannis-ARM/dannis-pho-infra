output "bucket_name" {
  value = alicloud_oss_bucket.photos.bucket
}

output "endpoint" {
  description = "Public OSS endpoint to configure in Pho"
  value       = "https://${alicloud_oss_bucket.photos.extranet_endpoint}"
}

output "region" {
  value = var.region
}

output "ram_user_names" {
  value = sort([for u in alicloud_ram_user.family : u.name])
}

output "ram_policy_name" {
  value = alicloud_ram_policy.pho.policy_name
}
