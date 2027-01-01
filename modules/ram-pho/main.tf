locals {
  user_names = {
    for name in var.family_users : name => "pho-${var.environment}-${name}"
  }
  policy_names = {
    for name in var.family_users : name => "pho-${var.environment}-${name}-access"
  }
}

resource "alicloud_ram_user" "family" {
  for_each = var.family_users

  name         = local.user_names[each.key]
  display_name = local.user_names[each.key]

  lifecycle {
    prevent_destroy = true
  }
}

resource "alicloud_ram_policy" "pho" {
  for_each = var.family_users

  policy_name = local.policy_names[each.key]
  policy_document = templatefile("${path.module}/ram-policy.json", {
    bucket_name = var.bucket_name
    username    = each.key
  })
  description = "Least-privilege Pho access (${var.environment}/${each.key}): read/write/list under photos/${each.key}/, no delete"
}

resource "alicloud_ram_user_policy_attachment" "pho" {
  for_each = var.family_users

  user_name   = alicloud_ram_user.family[each.key].name
  policy_name = alicloud_ram_policy.pho[each.key].policy_name
  policy_type = "Custom"
}
