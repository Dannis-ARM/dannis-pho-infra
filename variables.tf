variable "region" {
  description = "Alibaba Cloud region for the OSS bucket"
  type        = string
  default     = "cn-shanghai"
}

variable "bucket_name" {
  description = "Globally unique OSS bucket name (3-63 chars, lowercase letters, digits, hyphens)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be 3-63 chars of lowercase letters, digits and hyphens, and must start and end with a letter or digit."
  }
}

variable "archive_after_days" {
  description = "Days before current versions under photos/ transition to Archive"
  type        = number
  default     = 30

  validation {
    condition     = var.archive_after_days >= 1
    error_message = "archive_after_days must be >= 1."
  }
}

variable "noncurrent_archive_after_days" {
  description = "Days before noncurrent versions under photos/ transition to Archive"
  type        = number
  default     = 30

  validation {
    condition     = var.noncurrent_archive_after_days >= 1
    error_message = "noncurrent_archive_after_days must be >= 1."
  }
}

variable "family_users" {
  description = "RAM user names for family members (one per person); each gets the least-privilege policy"
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for u in var.family_users : can(regex("^[a-zA-Z0-9._-]{1,64}$", u))])
    error_message = "Each RAM user name must match ^[a-zA-Z0-9._-]{1,64}$."
  }
}

variable "policy_name" {
  description = "Name of the custom RAM policy for Pho"
  type        = string
  default     = "pho-family-photo-access"
}
