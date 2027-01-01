# Committed non-sensitive inputs. Edit via PR.
environment = "prod"
region      = "cn-hangzhou"

# Prod bucket: real family photos.
bucket_name = "dannis-pho-prod-cn-hangzhou-1469991194280974"

archive_after_days            = 30
noncurrent_archive_after_days = 30

# Each member gets RAM user pho-prod-<name>, policy pho-prod-<name>-access,
# scoped to photos/<name>/.
family_users = [
  "yuyang",
  "jianing"
]

