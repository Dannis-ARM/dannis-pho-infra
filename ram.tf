resource "alicloud_ram_user" "family" {
  for_each = var.family_users

  name         = each.value
  display_name = each.value

  lifecycle {
    prevent_destroy = true
  }
}

resource "alicloud_ram_policy" "pho" {
  policy_name     = var.policy_name
  policy_document = templatefile("${path.module}/ram-policy.json", {
    bucket_name = var.bucket_name
  })
  description = "Least-privilege access for Pho: read/write/list only under photos/, no delete"

  lifecycle {
    prevent_destroy = true
  }
}

resource "alicloud_ram_user_policy_attachment" "pho" {
  for_each = alicloud_ram_user.family

  user_name   = each.value.name
  policy_name = alicloud_ram_policy.pho.policy_name
  policy_type = "Custom"
}
