output "user_names" {
  value = { for name, user in alicloud_ram_user.family : name => user.name }
}

output "policy_names" {
  value = { for name, policy in alicloud_ram_policy.pho : name => policy.policy_name }
}

output "user_prefixes" {
  value = { for name in var.family_users : name => "photos/${name}/" }
}
