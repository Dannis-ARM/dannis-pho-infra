variable "environment" {
  description = "Environment name (dev/prod); prefixes RAM user and policy names"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,16}$", var.environment))
    error_message = "environment must match ^[a-z0-9-]{1,16}$."
  }
}

variable "region" {
  description = "Alibaba Cloud region for the OSS bucket"
  type        = string
  default     = "cn-shanghai"
}

variable "bucket_name" {
  description = "Globally unique OSS bucket name for this environment"
  type        = string
}

variable "archive_after_days" {
  description = "Days before current versions under photos/ transition to Archive"
  type        = number
  default     = 30
}

variable "noncurrent_archive_after_days" {
  description = "Days before noncurrent versions under photos/ transition to Archive"
  type        = number
  default     = 30
}

variable "family_users" {
  description = "Short family member names; RAM users are named pho-<env>-<name>"
  type        = set(string)
  default     = []
}
