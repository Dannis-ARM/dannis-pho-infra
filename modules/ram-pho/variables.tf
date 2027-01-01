variable "environment" {
  description = "Environment name used as a prefix for RAM user and policy names"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,16}$", var.environment))
    error_message = "environment must match ^[a-z0-9-]{1,16}$."
  }
}

variable "bucket_name" {
  description = "Shared OSS bucket that the per-user policies apply to"
  type        = string
}

variable "family_users" {
  description = "Short names for family members; each gets its own policy scoped to photos/<name>/"
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for u in var.family_users : can(regex("^[a-zA-Z0-9._-]{1,48}$", u))])
    error_message = "Each family member name must match ^[a-zA-Z0-9._-]{1,48}$."
  }
}
