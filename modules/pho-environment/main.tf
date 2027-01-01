module "photo_bucket" {
  source = "../oss-photo-bucket"

  bucket_name                   = var.bucket_name
  archive_after_days            = var.archive_after_days
  noncurrent_archive_after_days = var.noncurrent_archive_after_days
}

module "ram_pho" {
  source = "../ram-pho"

  environment  = var.environment
  bucket_name  = module.photo_bucket.bucket_name
  family_users = var.family_users
}

output "bucket_name" {
  value = module.photo_bucket.bucket_name
}

output "endpoint" {
  value = module.photo_bucket.endpoint
}

output "region" {
  value = var.region
}

output "ram_user_names" {
  value = module.ram_pho.user_names
}

output "ram_policy_names" {
  value = module.ram_pho.policy_names
}

output "ram_user_prefixes" {
  value = module.ram_pho.user_prefixes
}
