# Security

## Reporting a vulnerability

Do not open a public issue. Report it privately through
[GitHub private vulnerability reporting](https://github.com/tf-scaleway-modules/terraform-scaleway-serverless/security/advisories/new).
See the [organization security policy](https://github.com/tf-scaleway-modules/.github/blob/main/SECURITY.md)
for scope and response times.

## What lands in state

| Item | In state | In plan file | Mitigation |
|------|----------|--------------|------------|
| `container_secret_environment_variables`, `function_secret_environment_variables` | Yes (sensitive; the provider has no write-only form) | Yes | Prefer a secret read at runtime from Secret Manager; encrypt the state backend and restrict access |
| `container_trigger_credentials` (SQS access and secret key, NATS credentials) | Yes (sensitive; no write-only form) | Yes | Use a dedicated, least-privilege Messaging and Queuing credential per trigger and rotate it; encrypt the state backend |
| `jobs[*].secret_references` | No secret value (only the Secret Manager ID, version and mount) | Yes (IDs only) | None needed; the value stays in Secret Manager |
| `*.environment_variables` | Yes (plain text, not secret) | Yes | Never put a secret there; the `secret_like_environment_variables` check warns |

Plan files and state are secrets: do not commit, upload or archive them. They hold the sensitive inputs that land in state by design (above). In addition, the Scaleway provider's `scaleway_secret_version` (used by the fixture and `examples/complete`, not by the module) keeps its write-only `data_wo` value in the provider-private part of the saved plan (`{"_new_extra_shim":{"data_wo":...}}` in member `tfplan`, OpenTofu 1.13.10 and Terraform 1.17.2, root variable `sensitive` and `ephemeral`); the state and `show -json` of the plan do not contain it. The module itself has no write-only input.

State must be stored encrypted with restricted access. `*.tfstate*`, `*.tfvars` and plan files must never be committed.

### DEVIATION(terraform-security): no write-only argument

`terraform-security` asks for write-only arguments where the provider offers them. It offers none here. Evidence (S4): provider `scaleway/scaleway` tag `v2.93.0`, commit `28f9ca834ac3fa5c5af0bc4d1a7f591c43109be1`, shallow clone, `grep -rniE 'WriteOnly|_wo\b' internal/services/container internal/services/function internal/services/jobs` (non-test files) finds nothing, whereas the same search finds write-only arguments in `secret/version.go` (`data_wo`), `rdb`, `redis`, `mongodb`, `iam` and others. In the schema `secret_environment_variables` is a sensitive map (`container.go`, `function.go`) and the SQS/NATS credentials of `scaleway_container_trigger` are plain sensitive strings. The inputs are therefore `sensitive` but not `ephemeral` (an ephemeral value cannot feed a non-write-only argument). Re-check the search at every provider floor raise.

## Network exposure

Containers and functions default to `privacy = "private"` (IAM token required) and HTTPS only; turning it off (`https_connections_only = false`, `http_option = "enabled"`) raises the `plaintext_http` plan-time warning. A container has no internet endpoint unless `public_endpoint = true`. `privacy = "public"` is an explicit opt-in and raises the `public_exposure` plan-time warning. Prefer a Private Network and the private endpoint of containers for service-to-service traffic. Pin container and job images by digest.

## Least-privilege integration run

Permission set names checked against `scw iam permission-set list` (CLI 2.66.2, 2026-11-28); all exist.

**The least-privilege key (`MODE=least`) is never granted `IAMManager` or any IAM write set.** It holds:

| Permission sets | Needed for |
|-----------------|-----------|
| `ContainersFullAccess`, `FunctionsFullAccess`, `ServerlessJobsFullAccess`, `ProjectReadOnly` | What the module itself creates and destroys |
| `VPCFullAccess`, `PrivateNetworksFullAccess`, `SecretManagerFullAccess` | The fixture-only objects: a VPC and Private Network for the private-only container, and a secret with a write-only version for the job |

`SecretManagerReadOnly` is not enough for the fixture (it must create the secret) and not needed by the module: its description is "Read access to Secret Manager" (metadata; plaintext is `SecretManagerSecretAccess`) and the module only passes secret IDs, it never reads them. A real deployment that only passes existing secret and Private Network IDs needs just the first row.

In least mode the fixture sets `smoke = false`: it creates no IAM application, policy or API key, makes no authenticated smoke call and lists no IAM objects. Those exist only in `owner` mode: an IAM application, policy and API key limited to `ContainersPrivateAccess` and `FunctionsPrivateAccess` on the project, used for the smoke call instead of the owner key, destroyed with the fixture.

The CI secrets `SCW_ACCESS_KEY`, `SCW_SECRET_KEY`, `SCW_DEFAULT_PROJECT_ID` (and the `_LEAST` pair) belong to the GitHub environment `scaleway-sandbox`, restricted to `main` and `v*` tags.
