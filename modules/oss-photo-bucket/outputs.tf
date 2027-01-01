output "bucket_name" {
  value = alicloud_oss_bucket.photos.bucket
}

output "endpoint" {
  description = "Public OSS endpoint to configure in Pho"
  value       = "https://${alicloud_oss_bucket.photos.extranet_endpoint}"
}
