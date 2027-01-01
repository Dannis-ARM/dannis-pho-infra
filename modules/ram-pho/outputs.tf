output "user_names" {
  value = sort([for u in alicloud_ram_user.family : u.name])
}

output "policy_name" {
  value = alicloud_ram_policy.pho.policy_name
}
