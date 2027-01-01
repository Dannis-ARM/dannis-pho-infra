resource "alicloud_oss_bucket" "photos" {
  bucket          = var.bucket_name
  storage_class   = "Standard"
  redundancy_type = "LRS"
  force_destroy   = false

  # Always enabled and never configurable: versioning is the main protection
  # against accidental overwrite/delete of family photos.
  versioning {
    status = "Enabled"
  }

  server_side_encryption_rule {
    sse_algorithm = "AES256"
  }

  # OSS rejects two rules sharing the same prefix ("Found same prefix in
  # different rules"), so transitions and abort-multipart live in one rule.
  lifecycle_rule {
    id      = "archive-photos"
    prefix  = "photos/"
    enabled = true

    transitions {
      days          = var.archive_after_days
      storage_class = "Archive"
    }

    # Noncurrent versions are archived, never expired. Deleting old versions
    # automatically would weaken protection against accidental deletion.
    noncurrent_version_transition {
      days          = var.noncurrent_archive_after_days
      storage_class = "Archive"
    }

    abort_multipart_upload {
      days = var.abort_multipart_after_days
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "alicloud_oss_bucket_acl" "photos" {
  bucket = alicloud_oss_bucket.photos.bucket
  acl    = "private"
}

resource "alicloud_oss_bucket_public_access_block" "photos" {
  bucket              = alicloud_oss_bucket.photos.bucket
  block_public_access = true
}

resource "alicloud_oss_bucket_archive_direct_read" "photos" {
  bucket  = alicloud_oss_bucket.photos.bucket
  enabled = true
}
