# Copy to terraform.tfvars (gitignored). CI uses GitHub Environment variables.
region = "cn-hangzhou"

# Dev bucket, separate from prod.
bucket_name = "dannis-pho-dev-cn-hangzhou-1469991194280974"

archive_after_days            = 30
noncurrent_archive_after_days = 30

# RAM users become pho-dev-<name>.
family_users = [
  "yuyang",
]
