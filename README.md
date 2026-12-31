# dannis-pho-infra

Terraform for the family photo setup: an Alibaba Cloud OSS bucket with
lifecycle archiving, archive direct read, public access blocked, and
least-privilege RAM users for the Pho iPhone app.

Terraform manages **infrastructure only** (bucket, lifecycle, RAM users and
policy). It does **not** manage photo objects or AccessKeys.

## Layout

```
versions.tf               Terraform + alicloud provider (~> 2.8, latest 2.x)
providers.tf              region = var.region
variables.tf              region, bucket_name, lifecycle days, family_users
oss.tf                    bucket, ACL, public access block, archive direct read, lifecycle
ram.tf                    RAM users, custom policy, attachments
ram-policy.json           policy document (${bucket_name} placeholder)
outputs.tf                bucket name, endpoint, region, RAM info
terraform.tfvars.example  copy to terraform.tfvars
.env.example              Pho test key (verify_access.py)
.env.terraform.example    Terraform credentials (source it)
scripts/install-terraform.sh   download + checksum + install Terraform (you run it)
scripts/verify_access.py       verify the Pho key against the RAM policy
```

## 1. Install Terraform (you run the script)

```bash
bash scripts/install-terraform.sh          # latest stable
# or pin a version:
bash scripts/install-terraform.sh 1.9.8
```

Installs to `~/.local/bin/terraform` (override with `INSTALL_DIR=...`),
verifies the official SHA256, no sudo. The script only downloads Terraform;
the `aliyun/alicloud` provider is fetched later by `terraform init`.

## 2. Configure

```bash
cp terraform.tfvars.example terraform.tfvars
cp .env.terraform.example .env.terraform
# edit terraform.tfvars (unique bucket_name, family_users)
# edit .env.terraform (fill in credentials, then:)
source .env.terraform
```

Terraform uses `ALICLOUD_ACCESS_KEY`, `ALICLOUD_SECRET_KEY`, `ALICLOUD_REGION`
from the environment. Do not put credentials in `.tfvars` or in git.

## 3. Apply

```bash
terraform init
terraform plan
terraform apply
```

What gets created:
- OSS bucket (Standard, LRS, Versioning, AES256, private, public access blocked)
- Lifecycle: current and noncurrent versions under `photos/` -> Archive after
  `archive_after_days`; abort incomplete multipart uploads after 7 days
- Archive Direct Read enabled (read Archive objects without restore)
- One RAM user per `family_users` entry, attached to the least-privilege policy

`prevent_destroy` is set on the bucket, RAM users and policy.

## 4. Create AccessKeys manually

Terraform deliberately does **not** create AccessKeys (the Secret would be
stored in plaintext in Terraform state). For each RAM user:

1. Alibaba Cloud console -> RAM -> Users -> create AccessKey (OpenAPI / CLI).
2. Store the AccessKey in a password manager.
3. Put the credentials in the root `.env` file for testing (see `.env.example`).

## 5. Verify the Pho AccessKey

```bash
python3 -m venv .venv
.venv/bin/pip install -r scripts/requirements.txt
.venv/bin/python scripts/verify_access.py
```

The script reads the root `.env` (or environment), never prints secrets, and checks:

Allowed (must PASS):
- HeadBucket
- PutObject / GetObject / ListObjectsV2 under `photos/`
- Multipart upload under `photos/` (5 MiB; skip with `--skip-multipart`)

Denied (must PASS):
- PutObject outside `photos/` (e.g. `index/`)
- DeleteObject and DeleteObjectVersion
- ListObjectsV2 without prefix or outside `photos/`

It leaves a few small test objects under `photos/_access_test/<run-id>/`
because the tested key has no delete permission. Clean them up later as the
bucket owner (console or `ossutil rm -r`). Exit code 0 means all checks passed.

If S3 compatibility gives signature/addressing errors, adjust
`OSS_ADDRESSING_STYLE` and `OSS_SIGNATURE_VERSION` in `.env`.

## 6. Configure Pho

- Endpoint: `terraform output -raw endpoint` (e.g. `https://oss-cn-shanghai.aliyuncs.com`)
- Region: `cn-shanghai`
- Bucket: `terraform output -raw bucket_name`
- Keys: the AccessKey created in step 4
- Bucket prefix / path: `photos/`

## Notes

- **Archive minimum storage duration** is 60 days on OSS Archive. Transitioning
  at 30 days is fine, but deleting/overwriting an object within 60 days of
  archiving incurs an early-deletion charge. With Versioning on, overwrites
  keep old versions (which are also archived by the noncurrent rule).
- **State** is local by default (`terraform.tfstate`, gitignored). It holds no
  AccessKey since Terraform doesn't create them, but still back it up safely
  and consider a remote backend with locking later. Commit
  `.terraform.lock.hcl` if it is generated.
- **Manual console changes** are not blocked by `prevent_destroy`; that only
  guards Terraform-initiated destruction.
- If you prefer to create the RAM policy in the console instead of via
  Terraform, use `ram-policy.json` and replace `${bucket_name}` with the real
  bucket name; otherwise the Terraform resource is the source of truth.
- Before `apply`, `terraform validate` should be run once Terraform is installed.
  This repo has not been validated against a live Alibaba Cloud account.
