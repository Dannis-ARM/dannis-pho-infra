variable "environment" {
  description = "Environment name (dev/prod); prefixes RAM user and policy names"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,16}$", var.environment))
    error_message = "environment must match ^[a-z0-9-]{1,16}$."
  }
}

variable "region" {
  type    = string
  default = "cn-hangzhou"
}

variable "bucket_name" {
  type = string
}

variable "archive_after_days" {
  type    = number
  default = 30
}

variable "noncurrent_archive_after_days" {
  type    = number
  default = 30
}

variable "family_users" {
  type    = set(string)
  default = []
}
