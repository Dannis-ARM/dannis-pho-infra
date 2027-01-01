# AGENTS

## Alibaba Cloud credentials

Use the current official environment variable names, not the legacy `ALICLOUD_*` names:

| Purpose | Deprecated | Current standard |
|---|---|---|
| AccessKey ID | `ALICLOUD_ACCESS_KEY` | `ALIBABA_CLOUD_ACCESS_KEY_ID` |
| AccessKey Secret | `ALICLOUD_SECRET_KEY` | `ALIBABA_CLOUD_ACCESS_KEY_SECRET` |

## Regions

Use `cn-hangzhou` (lowercase, hyphenated). Do not use `cn-shanghai` or misspell it as `hangzou`.
