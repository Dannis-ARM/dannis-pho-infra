resource "alicloud_oss_bucket" "photos" {
  bucket          = var.bucket_name
  storage_class   = "Standard"
  redundancy_type = "LRS"
  force_destroy   = false

  versioning {
    status = "Enabled"
  }

  server_side_encryption_rule {
    sse_algorithm = "AES256"
  }

  lifecycle_rule {
    id      = "archive-photos"
    prefix  = "photos/"
    enabled = true

    transitions {
      days          = var.archive_after_days
      storage_class = "Archive"
    }

    # Versioning is enabled, so overwrites/deletes leave noncurrent versions
    # behind. Archive them too, otherwise they stay in Standard forever.
    noncurrent_version_transition {
      days          = var.noncurrent_archive_after_days
      storage_class = "Archive"
    }
  }

  lifecycle_rule {
    id      = "abort-incomplete-uploads"
    prefix  = "photos/"
    enabled = true

    abort_multipart_upload {
      days = 7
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
