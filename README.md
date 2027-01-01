# dannis-pho-infra

Terraform infrastructure for a family photo archive on Alibaba Cloud OSS, built
for the [Pho](https://pho.tools/zh/) iPhone photo app. Two isolated environments
(`dev`, `prod`) share one root configuration and one GitHub Actions pipeline.

## Highlights

- **Standard** OSS bucket with LRS redundancy, AES256 encryption, and private ACL
- **Versioning always enabled**; lifecycle rules archive current and noncurrent
  versions under `photos/` to **Archive**
- **Archive Direct Read** enabled, so archived photos remain readable without restore
- **Per-member isolation**: each family member gets a dedicated RAM user, policy,
  and prefix (`photos/<name>/`) in the shared bucket
- **Least privilege**: no delete, no bucket configuration writes, and no access
  to other members' prefixes
- **Public access blocked** and Terraform `prevent_destroy` guards on stateful resources

> [!NOTE]
> Terraform manages **infrastructure only** — buckets, lifecycle rules, RAM users,
> and policies. Photo objects are uploaded by Pho, and AccessKeys are created
> manually and never stored in Terraform state.

## Architecture

```text
Pho (iPhone) ── S3-compatible API ──▶ OSS bucket /photos/<user>/
                                         │
              Lifecycle (30d default) ───┼──▶ Archive (current + noncurrent)
                                         │
         Archive Direct Read (enabled) ◀─┘    transparent reads, no restore
```

Each environment has one shared bucket and, per family member, one RAM user,
one policy, and one attachment. A member's policy only allows access to their
own prefix (`photos/<name>/`), so a leaked AccessKey cannot reach another
member's photos.

| Resource | Purpose |
|---|---|
| `alicloud_oss_bucket` | Shared bucket, versioning, AES256, lifecycle rules |
| `alicloud_oss_bucket_acl` | Private access |
| `alicloud_oss_bucket_public_access_block` | Block all public access |
| `alicloud_oss_bucket_archive_direct_read` | Real-time reads of Archive objects |
| `alicloud_ram_user` + `alicloud_ram_policy` + attachment | Per member: user `pho-<env>-<name>`, policy `pho-<env>-<name>-access`, scoped to `photos/<name>/` |

Dev and prod use the same root configuration and modules. Only bucket name, RAM
names, state prefix, and tfvars differ. RAM user and policy names are prefixed
with `pho-<env>-` because RAM resources are account-global.

## Repository layout

```text
modules/
  pho-environment/        composes the bucket + RAM modules for one environment
  oss-photo-bucket/       bucket, ACL, public access block, archive direct read, lifecycle
  ram-pho/                per-user RAM users, policies, attachments, ram-policy.json
environments/
  main.tf                 single root: backend, provider, module "pho", outputs
  variables.tf            single root variables (environment, region, bucket_name, ...)
  dev|prod/
    backend.hcl           per-env state prefix (dannis-pho-infra/<env>)
    terraform.tfvars      committed; non-sensitive inputs (environment, region, bucket_name, family_users)
scripts/
  install-terraform.sh    download, checksum-verify, and install Terraform
  verify_access.py        test a Pho AccessKey against the RAM policy (run with uv)
.github/workflows/
  terraform-plan.yml      read-only checks on PR for dev and prod
  terraform-apply.yml     apply dev on main; apply prod on release tags
AGENTS.md                 repository conventions for AI agents
```

## Prerequisites

- Terraform `>= 1.6.0`, provider `aliyun/alicloud ~> 2.8` (fetched by `terraform init`)
- Out-of-band state infrastructure referenced by `environments/main.tf` and
  `environments/<env>/backend.hcl`: an OSS state bucket and a TableStore lock
  table. These are **not** managed by this repository.
- Alibaba Cloud credentials with OSS + RAM permissions for local runs
- `uv` for the verification script; `jq` + `curl` + `unzip` for the install script

## Quick start

### 1. Install Terraform

```bash
bash scripts/install-terraform.sh            # latest stable
bash scripts/install-terraform.sh 1.9.8      # or pin a version
```

Installs to `~/.local/bin/terraform` (override with `INSTALL_DIR=...`), verifies
the official SHA256, and needs no sudo. You can also use any Terraform binary
already on `PATH`.

### 2. Configure and apply an environment

`environments/dev/terraform.tfvars` and `environments/prod/terraform.tfvars`
are committed and hold non-sensitive inputs (`environment`, `region`,
`bucket_name`, `family_users`, lifecycle days). Edit them via a normal PR.

```bash
export ALIBABA_CLOUD_ACCESS_KEY_ID=...
export ALIBABA_CLOUD_ACCESS_KEY_SECRET=...
# optional: export ALIBABA_CLOUD_REGION_ID=cn-hangzhou

cd environments
terraform init -backend-config=dev/backend.hcl
terraform validate
terraform plan -var-file=dev/terraform.tfvars
terraform apply -var-file=dev/terraform.tfvars
```

For production, run the same commands with `prod/backend.hcl` and
`prod/terraform.tfvars`. When switching environments in an already-initialized
directory, add `-reconfigure` to `terraform init` so the backend prefix changes:

```bash
terraform init -reconfigure -backend-config=prod/backend.hcl
terraform plan -var-file=prod/terraform.tfvars
```

Never put credentials in tfvars.

> [!IMPORTANT]
> Use the current Alibaba Cloud variable names
> `ALIBABA_CLOUD_ACCESS_KEY_ID` / `ALIBABA_CLOUD_ACCESS_KEY_SECRET`, not the
> legacy `ALICLOUD_ACCESS_KEY` / `ALICLOUD_SECRET_KEY` names.

Outputs after apply:

| Output | Use |
|---|---|
| `endpoint` | `https://oss-<region>.aliyuncs.com` — configure in Pho |
| `region` | Region name, e.g. `cn-hangzhou` |
| `bucket_name` | Shared OSS bucket name |
| `ram_user_names` | Map of member name → RAM user (e.g. `pho-dev-yuyang`) |
| `ram_policy_names` | Map of member name → attached policy (e.g. `pho-dev-yuyang-access`) |
| `ram_user_prefixes` | Map of member name → assigned prefix (e.g. `photos/yuyang/`) |

### 3. Create AccessKeys manually

Terraform intentionally does **not** create AccessKeys: a generated secret would
be written to Terraform state in plaintext. For each `ram_user_names` entry:

1. Alibaba Cloud console → RAM → Users → create AccessKey.
2. Store the AccessKey in a password manager.
3. Use it as the S3-compatible key in Pho with prefix `photos/<name>/`.

### 4. Verify the AccessKey

`scripts/verify_access.py` reads `ALIBABA_CLOUD_ACCESS_KEY_ID`,
`ALIBABA_CLOUD_ACCESS_KEY_SECRET`, `OSS_BUCKET`, `OSS_REGION`, and `OSS_PREFIX`
from a root `.env` file or the environment. For each member, set
`OSS_PREFIX=photos/<name>` (for example `OSS_PREFIX=photos/yuyang`) and use that
member's AccessKey. The script never prints secrets.

```bash
uv run scripts/verify_access.py
uv run scripts/verify_access.py --skip-multipart   # skip the 5 MiB upload test
```

| Expected result | Checks |
|---|---|
| **Allowed** | HeadBucket, GetBucketLocation, ListBuckets, PutObject/GetObject/ListObjectsV2/multipart under `OSS_PREFIX/` |
| **Denied** | PutObject/ListObjectsV2 outside `OSS_PREFIX/` (including other members' prefixes and bucket root), DeleteObject, DeleteObjectVersion |

> [!NOTE]
> Test objects remain under `<OSS_PREFIX>/_access_test/<run-id>/` because the key
> has no delete permission; remove them later as the bucket owner. Exit code `0`
> means every check matched expectations.

OSS requires virtual-hosted-style requests for S3-compatible access;
`OSS_ADDRESSING_STYLE` defaults to `virtual` (`path` is also accepted) and
`OSS_SIGNATURE_VERSION` defaults to `s3v4` (`s3` is also accepted). Override
them in `.env` only if needed.

## CI/CD with GitHub Actions

Phase 1 uses one static deployment AccessKey per environment stored as GitHub
**Environment secrets**. Moving to OIDC/STS is planned for Phase 2.

| Workflow | Trigger | Action |
|---|---|---|
| `terraform-plan.yml` | Pull request → `main` | `terraform fmt -check`, `init`, `validate`, `plan` for `dev` and `prod` in parallel; read-only |
| `terraform-apply.yml` | Push to `main` | `apply` **dev** automatically |
| `terraform-apply.yml` | Push release tag `v*` or `release-*` (e.g. `v1.0.0`, `release-1.0.0`) | `apply` **prod** — the only prod trigger |
| `terraform-apply.yml` | Manual `workflow_dispatch` | `apply` **dev** |

Configure each GitHub Environment (`dev`, `prod`):

| Type | Name | Value |
|---|---|---|
| Secret | `ALIBABA_CLOUD_ACCESS_KEY_ID` | Deployment RAM user AccessKey ID, scoped to that environment |
| Secret | `ALIBABA_CLOUD_ACCESS_KEY_SECRET` | Matching AccessKey Secret |

Non-sensitive inputs come from the committed
`environments/<env>/terraform.tfvars` and the state prefix from
`environments/<env>/backend.hcl`; no `TF_VAR_*` variables are needed in CI.

> [!WARNING]
> Add **Required reviewers** to the `prod` GitHub Environment. Prod applies run
> only from `v*` or `release-*` tags, but the environment approval is the human
> gate before touching production photos.

Use the same deployment permission template for dev and prod; only the
resources each environment's credentials can reach differ. There is no GitHub
`concurrency` group — the TableStore state lock already rejects concurrent
applies.

## Security and data protection

- **Versioning** is hardcoded `Enabled` in the module, not a variable.
- **Noncurrent versions are archived, never auto-expired**; lifecycle has no
  `expiration` rule for photos.
- **Per-user RAM policies**: each member's policy allows only
  `photos/<name>/*` reads/writes/list/multipart, plus read-only bucket metadata
  (`HeadBucket`, `GetBucketInfo`, `GetBucketLocation`) and account-level
  `ListBuckets` (needed by S3 drive clients). All policies explicitly deny
  `DeleteObject`, `DeleteObjectVersion`, `DeleteBucket`, and bucket
  configuration writes.
- **Public access** is blocked at bucket level and ACL is `private`.
- **`prevent_destroy`** is set on the bucket and RAM users; RAM policies are
  recreated by Terraform if removed.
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
