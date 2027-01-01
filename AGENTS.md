# AGENTS

## Alibaba Cloud credentials

Use the current official environment variable names, not the legacy `ALICLOUD_*` names:

| Purpose | Deprecated | Current standard |
|---|---|---|
| AccessKey ID | `ALICLOUD_ACCESS_KEY` | `ALIBABA_CLOUD_ACCESS_KEY_ID` |
| AccessKey Secret | `ALICLOUD_SECRET_KEY` | `ALIBABA_CLOUD_ACCESS_KEY_SECRET` |

## Regions

Use `cn-hangzhou` (lowercase, hyphenated). Do not use `cn-shanghai` or misspell it as `hangzou`.

## Environment changes

The user exclusively performs all changes to cloud environments and Terraform
state. Agents must NEVER run commands or API calls that create, modify, or
delete remote resources or state, including:

- `terraform apply`, `import`, `state rm`, `state mv`, `taint`/`untaint`, or any other state or infrastructure mutation
- RAM, OSS, IAM, or other cloud write APIs (creating, updating, deleting, attaching, or detaching resources or policies, AccessKeys, buckets, or objects)
- scripts that write or delete cloud objects, including `scripts/verify_access.py` (it uploads test objects)

Agents may only perform read-only operations against environments (for
example `terraform plan`, `terraform state list/show`, and read-only
describe/list/get API calls). When a change is needed, provide the exact
commands or plan for the user to execute.
