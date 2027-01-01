# dannis-pho-infra

Terraform infrastructure for a family photo archive on Alibaba Cloud OSS, built
for the Pho iPhone photo app. Two isolated environments (`dev`, `prod`) share
one set of Terraform modules and one GitHub Actions pipeline.

- **Standard** OSS bucket, LRS redundancy, AES256 encryption, private ACL
- **Versioning always enabled**; lifecycle archives current and noncurrent
  versions under `photos/` to **Archive**
- **Archive Direct Read** enabled so archived photos stay readable without restore
- **Least-privilege RAM users** per family member (no delete, no bucket config)
- **Public access blocked**, Terraform `prevent_destroy` guards on stateful resources

> [!NOTE]
> Terraform manages **infrastructure only** — buckets, lifecycle, RAM users and
> policies. Photo objects are uploaded by Pho, and AccessKeys are created
> manually and never stored in Terraform state.

## Architecture

```
Pho (iPhone) ── S3-compatible API ──▶ OSS bucket /photos/
                                         │
              Lifecycle (30d default) ───┼──▶ Archive (current + noncurrent)
                                         │
         Archive Direct Read (enabled) ◀─┘    transparent reads, no restore
```

Per environment, Terraform creates:

| Resource | Purpose |
|---|---|
| `alicloud_oss_bucket` | Bucket, versioning, AES256, lifecycle rules |
| `alicloud_oss_bucket_acl` | Private access |
| `alicloud_oss_bucket_public_access_block` | Block all public access |
| `alicloud_oss_bucket_archive_direct_read` | Real-time reads of Archive objects |
| `alicloud_ram_user` + `alicloud_ram_policy` + attachment | One `pho-<env>-<name>` user per family member, attached to `pho-<env>-family-photo-access` |

Dev and prod use the same module code; only bucket name, RAM names, state
prefix, and tfvars differ. RAM user and policy names are prefixed with
`pho-<env>-` because RAM resources are account-global.

## Repository layout

```
modules/
  pho-environment/        composes the bucket + RAM modules for one environment
  oss-photo-bucket/       bucket, ACL, public access block, archive direct read, lifecycle
  ram-pho/                RAM users, custom policy, attachments, ram-policy.json
environments/
  dev|prod/
    backend.tf            OSS remote state (prefix dannis-pho-infra/<env>) + TableStore lock
    main.tf               provider + module "pho"
    variables.tf
    terraform.tfvars        committed; non-sensitive inputs (region, bucket_name, family_users)
scripts/
  install-terraform.sh    download, checksum-verify, and install Terraform (you run it)
  verify_access.py        test a Pho AccessKey against the RAM policy (run with uv)
.github/workflows/
  terraform-plan.yml      read-only checks on PR
  terraform-apply.yml     apply dev on main; apply prod on release tags
AGENTS.md                 repository conventions for AI agents
```

## Prerequisites

- Terraform `>= 1.6.0`, provider `aliyun/alicloud ~> 2.8` (fetched by `terraform init`)
- Out-of-band state infrastructure referenced by `environments/*/backend.tf`:
  an OSS state bucket and a TableStore lock table. These are **not** managed by
  this repository.
- Alibaba Cloud credentials with OSS + RAM permissions for local runs
- `uv` for the verification script, `jq` + `curl` + `unzip` for the install script

## Quick start

### 1. Install Terraform

```bash
bash scripts/install-terraform.sh            # latest stable
bash scripts/install-terraform.sh 1.9.8      # or pin a version
```

Installs to `~/.local/bin/terraform` (override with `INSTALL_DIR=...`), verifies
the official SHA256, and needs no sudo. You can also use any Terraform binary
you already have on `PATH`.

### 2. Configure and apply an environment

`environments/dev/terraform.tfvars` and `environments/prod/terraform.tfvars`
are committed and hold the non-sensitive inputs (`region`, `bucket_name`,
`family_users`, lifecycle days). Edit them via a normal PR.

```bash
export ALIBABA_CLOUD_ACCESS_KEY_ID=...
export ALIBABA_CLOUD_ACCESS_KEY_SECRET=...
# optional: export ALIBABA_CLOUD_REGION_ID=cn-hangzhou

cd environments/dev
terraform init
terraform validate
terraform plan
terraform apply
```

Repeat in `environments/prod` for production. Never put credentials in tfvars.

> [!IMPORTANT]
> Use the current Alibaba Cloud variable names
> `ALIBABA_CLOUD_ACCESS_KEY_ID` / `ALIBABA_CLOUD_ACCESS_KEY_SECRET`, not the
> legacy `ALICLOUD_ACCESS_KEY` / `ALICLOUD_SECRET_KEY` names.

Outputs after apply:

| Output | Use |
|---|---|
| `endpoint` | `https://oss-<region>.aliyuncs.com` — configure in Pho |
| `region` | Region name, e.g. `cn-hangzhou` |
| `bucket_name` | OSS bucket name |
| `ram_user_names` | Created RAM users |
| `ram_policy_name` | Attached custom policy |

### 3. Create AccessKeys manually

Terraform intentionally does **not** create AccessKeys: a generated Secret
would be written to Terraform state in plaintext. For each `ram_user_names`
entry:

1. Alibaba Cloud console → RAM → Users → create AccessKey.
2. Store the AccessKey in a password manager.
3. Use it as the S3-compatible key in Pho (bucket/prefix `photos/`).

### 4. Verify the AccessKey

`scripts/verify_access.py` reads `ALIBABA_CLOUD_ACCESS_KEY_ID`,
`ALIBABA_CLOUD_ACCESS_KEY_SECRET`, `OSS_BUCKET`, and `OSS_REGION` from a root
`.env` file or the environment. It never prints secrets.

```bash
uv run scripts/verify_access.py
uv run scripts/verify_access.py --skip-multipart   # skip the 5 MiB upload test
```

| Expected result | Checks |
|---|---|
| **Allowed** | HeadBucket, GetBucketLocation, ListBuckets, PutObject/GetObject under `photos/`, ListObjectsV2 under `photos/_access_test/`, multipart upload |
| **Denied** | PutObject outside `photos/`, DeleteObject, DeleteObjectVersion, ListObjectsV2 at bucket root or outside `photos/` |

Test objects remain under `photos/_access_test/<run-id>/` because the key has
no delete permission; remove them later as the bucket owner. Exit code `0`
means every check matched expectations.

If the S3-compatible API reports signature or addressing errors, set
`OSS_ADDRESSING_STYLE` (`path` default, or `virtual`) and
`OSS_SIGNATURE_VERSION` (`s3v4` default, or `s3`) in `.env`.

## CI/CD with GitHub Actions

Phase 1 uses one static deployment AccessKey per environment stored as GitHub
**Environment secrets**. Moving to OIDC/STS is planned for Phase 2.

| Workflow | Trigger | Action |
|---|---|---|
| `terraform-plan.yml` | Pull request → `main` | `terraform fmt -check`, `init`, `validate`, `plan` for `dev` and `prod` in parallel; read-only |
| `terraform-apply.yml` | Push to `main` | `apply` **dev** automatically |
| `terraform-apply.yml` | Push tag `v*` (e.g. `v1.0.0`) | `apply` **prod** — the only prod trigger |
| `terraform-apply.yml` | Manual `workflow_dispatch` | `apply` **dev** |

Configure each GitHub Environment (`dev`, `prod`):

| Type | Name | Value |
|---|---|---|
| Secret | `ALIBABA_CLOUD_ACCESS_KEY_ID` | Deployment RAM user AccessKey ID, scoped to that environment |
| Secret | `ALIBABA_CLOUD_ACCESS_KEY_SECRET` | Matching AccessKey Secret |

Non-sensitive inputs come from the committed
`environments/<env>/terraform.tfvars`; no `TF_VAR_*` variables are needed in CI.

> [!WARNING]
> Add **Required reviewers** to the `prod` GitHub Environment. Prod applies run
> only from `v*` tags, but the environment approval is the human gate before
> touching production photos.

Use the same deployment permission template for dev and prod; only the
resources each environment's credentials can reach differ. There is no GitHub
`concurrency` group — the TableStore state lock already rejects concurrent
applies.

## Security and data protection

- **Versioning** is hardcoded `Enabled` in the module, not a variable.
- **Noncurrent versions are archived, never auto-expired**; lifecycle has no
  `expiration` rule for photos.
- **Pho RAM policy** allows only `photos/*` reads/writes/list/multipart plus
  read-only bucket metadata (`HeadBucket`, `GetBucketInfo`,
  `GetBucketLocation`) and account-level `ListBuckets` (needed by S3 drive
  clients), and explicitly denies `DeleteObject`, `DeleteObjectVersion`,
  `DeleteBucket`, and bucket configuration writes.
- **Public access** is blocked at bucket level and ACL is `private`.
- **`prevent_destroy`** is set on the bucket, RAM users, and policy.
- **No AccessKeys in Terraform**: secrets stay out of state and git.

> [!CAUTION]
> Versioning protects against accidental object overwrite/deletion, not against
> bucket or account deletion. An independent backup (cross-region replication
> or `ossutil` copy) is not included here.

## Operational notes

- **Archive minimum storage duration** is 60 days on OSS Archive. Objects
  deleted or overwritten within 60 days of being archived incur an early-deletion
  charge, even with Versioning on.
- **Archive Direct Read** is enabled at bucket level and applies to Archive
  objects under any prefix.
- **Manual console changes** bypass `prevent_destroy`; that guard only applies
  to Terraform-initiated destruction.
- **State**: OSS remote state with TableStore locking, `encrypt = true`. Prefixes
  are `dannis-pho-infra/dev` and `dannis-pho-infra/prod`. Commit
  `.terraform.lock.hcl` when it is generated.
- **Provider**: `aliyun/alicloud ~> 2.8` (latest 2.x). CI pins Terraform to
  `1.17.3`; update it in both workflow files when upgrading.
- **Validation**: CI runs `terraform validate` on every PR. Run it locally after
  changing modules; a live `terraform apply` is still required to confirm cloud
  API behavior.

### User Tools
https://pho.tools/zh/