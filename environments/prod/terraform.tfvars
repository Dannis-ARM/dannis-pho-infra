# Copy to terraform.tfvars (gitignored). CI uses GitHub Environment variables.
region = "cn-hangzhou"

# Prod bucket: real family photos.
bucket_name = "dannis-pho-prod-cn-hangzhou-1469991194280974"

archive_after_days            = 30
noncurrent_archive_after_days = 30

# RAM users become pho-prod-<name>.
family_users = [
  "yuyang",
  "jianing"
]

