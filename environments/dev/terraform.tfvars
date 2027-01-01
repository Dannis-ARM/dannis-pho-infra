# Committed non-sensitive inputs. Edit via PR.
environment = "dev"
region      = "cn-hangzhou"

# Dev bucket, separate from prod.
bucket_name = "dannis-pho-dev-cn-hangzhou-1469991194280974"

archive_after_days            = 30
noncurrent_archive_after_days = 30

# Each member gets RAM user pho-dev-<name>, policy pho-dev-<name>-access,
# scoped to photos/<name>/.
family_users = [
  "yuyang",
]
