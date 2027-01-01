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

variable "abort_multipart_after_days" {
  description = "Days before incomplete multipart uploads are aborted"
  type        = number
  default     = 7

  validation {
    condition     = var.abort_multipart_after_days >= 1
    error_message = "abort_multipart_after_days must be >= 1."
  }
}
