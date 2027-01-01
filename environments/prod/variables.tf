variable "region" {
  type    = string
  default = "cn-shanghai"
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
