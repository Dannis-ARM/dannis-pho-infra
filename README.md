# dannis-pho-infra

Terraform for the family photo setup: Alibaba Cloud OSS buckets with
lifecycle archiving, archive direct read, public access blocked, and
least-privilege RAM users for the Pho iPhone app. `dev` and `prod` are
separate root configurations with separate state, sharing one set of modules.

Terraform manages **infrastructure only** (bucket, lifecycle, RAM users and
policy). It does **not** manage photo objects or AccessKeys.

## Layout

```
modules/
  pho-environment/        composes the modules below for one environment (shared by dev/prod)
  oss-photo-bucket/       bucket, ACL, public access block, archive direct read, lifecycle
  ram-pho/                RAM users, custom policy, attachments, ram-policy.json
environments/
  dev/                    backend.tf (state prefix .../dev), main.tf, variables.tf, tfvars
  prod/                   backend.tf (state prefix .../prod), main.tf, variables.tf, tfvars
scripts/
  install-terraform.sh    download + checksum + install Terraform (you run it)
  verify_access.py        verify a Pho AccessKey against the RAM policy (run with uv)
.github/workflows/
  terraform-plan.yml      PR: read-only fmt/validate/plan for dev + prod
  terraform-apply.yml     main: apply dev; tag v*: apply prod (needs approval); dispatch: dev
```

## Prerequisites (managed outside this repo)

- OSS state bucket + TableStore lock table referenced by `environments/*/backend.tf`.
- Terraform >= 1.6 on your machine (`scripts/install-terraform.sh`).
- Alibaba Cloud credentials with OSS + RAM permissions for local runs.

## 1. Configure an environment (local)

```bash
cp environments/dev/terraform.tfvars.example environments/dev/terraform.tfvars
# edit bucket_name, family_users, region

export ALIBABA_CLOUD_ACCESS_KEY_ID=...
export ALIBABA_CLOUD_ACCESS_KEY_SECRET=...
export ALIBABA_CLOUD_REGION_ID=cn-shanghai

cd environments/dev
terraform init
terraform validate
terraform plan
terraform apply
```

Use `environments/prod` the same way for production. `terraform.tfvars` is
gitignored. Do not put credentials in tfvars or git.

What gets created per environment:
- OSS bucket (Standard, LRS, **Versioning always enabled**, AES256, private,
  public access blocked, Archive Direct Read enabled)
- Lifecycle: current and noncurrent versions under `photos/` -> Archive after
  `archive_after_days`; abort incomplete multipart uploads after 7 days.
  Noncurrent versions are never auto-expired.
- RAM users named `pho-<env>-<name>` attached to policy
  `pho-<env>-family-photo-access`, built from the same `ram-policy.json` in
  both environments.

`prevent_destroy` is set on the bucket, RAM users and policy.

## 2. Create AccessKeys manually

Terraform deliberately does **not** create AccessKeys (the Secret would be
stored in plaintext in Terraform state). For each RAM user:

1. Alibaba Cloud console -> RAM -> Users -> create AccessKey.
2. Store the AccessKey in a password manager.
3. Put credentials in `.env` for testing (see below).

## 3. Verify a Pho AccessKey

`scripts/verify_access.py` reads `ALIBABA_CLOUD_ACCESS_KEY_ID`,
`ALIBABA_CLOUD_ACCESS_KEY_SECRET`, `OSS_BUCKET`, `OSS_REGION` from the
environment or a root `.env` file; it never prints secrets.

```bash
uv run scripts/verify_access.py
# skip the 5 MiB multipart test:
uv run scripts/verify_access.py --skip-multipart
```

Allowed (must PASS):
- HeadBucket
- PutObject / GetObject / ListObjectsV2 under `photos/`
- Multipart upload under `photos/`

Denied (must PASS):
- PutObject outside `photos/`
- DeleteObject and DeleteObjectVersion
- ListObjectsV2 without prefix or outside `photos/`

Test objects remain under `photos/_access_test/<run-id>/` because the tested
key has no delete permission; clean them up as bucket owner.

If S3 compatibility gives signature/addressing errors, adjust
`OSS_ADDRESSING_STYLE` / `OSS_SIGNATURE_VERSION` in `.env`.

## 4. Configure Pho

- Endpoint: `terraform output -raw endpoint`
- Region: `terraform output -raw region`
- Bucket: `terraform output -raw bucket_name`
- Keys: the AccessKey created in step 2
- Bucket prefix / path: `photos/`

## 5. GitHub Actions

Phase 1 uses one static deployment AccessKey per environment, stored as
GitHub **Environment secrets**. OIDC/STS is Phase 2.

Per GitHub Environment (`dev`, `prod`):
- Secret `ALIBABA_CLOUD_ACCESS_KEY_ID`, `ALIBABA_CLOUD_ACCESS_KEY_SECRET`: deployment RAM user keys
  scoped to that environment only. Use the same permission template for both.
- Variable `TF_REGION` (e.g. `cn-shanghai`), `TF_BUCKET_NAME`,
  `TF_FAMILY_USERS` (HCL list, e.g. `["member-1","member-2"]`).

Add required reviewers to the `prod` GitHub Environment, and restrict
deployments to the `main` branch.

Workflow behavior:
- `terraform-plan.yml` — PR to main: `terraform fmt -check`, `init`, `validate`,
  `plan` for dev and prod in parallel. Read-only, no apply.
- `terraform-apply.yml` — push to main: apply `dev` automatically.
- `terraform-apply.yml` — push a release tag matching `v*` (e.g. `v1.0.0`):
  apply `prod`. This is the only trigger for prod, and it is still gated by
  required reviewers on the `prod` GitHub Environment.
- `terraform-apply.yml` — manual `workflow_dispatch`: apply `dev`.
- No GitHub concurrency group: the TableStore state lock already prevents
  concurrent applies; a racing run fails with a lock error.

## Notes

- **Versioning** is hardcoded enabled in the module, not a variable, and
  noncurrent versions are archived rather than expired.
- **Archive minimum storage duration** is 60 days on OSS Archive. Deleting or
  overwriting an object within 60 days of archiving incurs an early-deletion
  charge.
- **RAM users/policies are account-global**: dev and prod in the same account
  rely on the `pho-<env>-` prefix to avoid collisions.
- **Manual console changes** are not blocked by `prevent_destroy`; that only
  guards Terraform-initiated destruction.
- **Backups**: Versioning does not protect against bucket/account deletion;
  an independent backup (cross-region replication or `ossutil` copy) is not
  included here.
- **Provider**: `aliyun/alicloud ~> 2.8` (latest 2.x).
- `terraform validate` has not been run in CI yet; run it locally after `init`.
