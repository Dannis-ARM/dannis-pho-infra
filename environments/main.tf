terraform {
  required_version = ">= 1.6.0"

  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 2.8"
    }
  }

  # Shared backend settings. The environment-specific state prefix is supplied
  # at init time via -backend-config=<env>/backend.hcl.
  backend "oss" {
    bucket  = "dannis-tfstate-1469991194280974"
    region  = "cn-hangzhou"
    encrypt = true

    tablestore_table    = "terraform_state_lock"
    tablestore_endpoint = "https://dannis-tfstate.cn-hangzhou.ots.aliyuncs.com"
  }
}

provider "alicloud" {
  region = var.region
}

module "pho" {
  source = "../modules/pho-environment"

  environment                   = var.environment
  region                        = var.region
  bucket_name                   = var.bucket_name
  archive_after_days            = var.archive_after_days
  noncurrent_archive_after_days = var.noncurrent_archive_after_days
  family_users                  = var.family_users
}

output "bucket_name" {
  value = module.pho.bucket_name
}

output "endpoint" {
  value = module.pho.endpoint
}

output "region" {
  value = module.pho.region
}

output "ram_user_names" {
  value = module.pho.ram_user_names
}

output "ram_policy_names" {
  value = module.pho.ram_policy_names
}

output "ram_user_prefixes" {
  value = module.pho.ram_user_prefixes
}
