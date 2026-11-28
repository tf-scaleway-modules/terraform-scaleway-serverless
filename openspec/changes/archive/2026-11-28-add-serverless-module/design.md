# Design: add-serverless-module

## Context

Greenfield module (see proposal.md). Reference architecture: `scaleway-rdb` (one `variables.tf` contract with validations, `checks.tf`, mock-provider tests, `examples/minimal|complete`). Provider `scaleway/scaleway` 2.93.0 (2026-11-20), docs and schema read at tag `v2.93.0`. Standards: `terraform-providers` (floor), `terraform-security` (secrets, checks), `terraform-state`, `terraform-versioning`, `terraform-module-structure` (split files, index header in `main.tf`), `quality-simplicity`, `quality-security`.

## Goals / Non-Goals

**Goals:** one module for Containers, Functions and Jobs; every group is a map defaulting to `{}`; secure defaults; no deprecated provider surface; an empty second plan.

**Non-Goals:** no Container/Function *tokens* (deprecated, replaced by IAM, which is the caller's concern), no registry namespace, no Messaging/Queuing, Secret Manager, VPC or IAM resources (callers pass IDs), no CI-owned Scaleway credentials (the protected variables are created by maintainers), no reuse of an existing namespace (v1 keeps one module-owned namespace per product), no namespace-level environment variables, no `container_cron`.

## Decisions

### D1. Resources, arguments and provider versions
All names verified in `docs/resources/*.md` and `internal/services/*` at v2.93.0. Release notes give the introducing version when one exists; otherwise "present in 2.93.0 schema".

| Resource (module address) | Arguments used | Since |
|---|---|---|
| `scaleway_container_namespace.this` (`for_each` over a one-element set when containers exist) | `name`, `description`, `tags`, `project_id`, `region` | 2.2.1 |
| `scaleway_container.this[key]` | `name`, `namespace_id`, `description`, `tags`, `image`, `port`, `cpu_limit`, `memory_limit_bytes`, `min_scale`, `max_scale`, `timeout`, `privacy`, `protocol`, `https_connections_only`, `sandbox` (2.42.0), `command`, `args`, `environment_variables`, `secret_environment_variables` (2.6.0), `registry_sha256`, `liveness_probe`, `startup_probe`, `scaling_option` (2.50.0), `private_network_id`, `enable_default_public_endpoint`, `enable_private_endpoint` (2.84.0; both sent by the module, derived from `public_endpoint` and `private_network_id`), `project_id`, `region`. Outputs `public_endpoint`, `private_endpoint`, `status`. | see left; probes, `https_connections_only`, `private_network_id`: present in 2.93.0 schema |
| `scaleway_container_domain.this["c/host"]` | `container_id`, `hostname`, `region` | 2.2.x |
| `scaleway_container_trigger.this[key]` | `container_id`, `name`, `description`, `tags`, `destination_config`, one of `cron`, `sqs` (`endpoint`, `queue_url`, `access_key`, `secret_key`, `project_id`, `region`), `nats` (`subject`, `server_urls`, `credentials_file_content`, `project_id`, `region`), `region` | 2.24.0 |
| `scaleway_function_namespace.this` | `name`, `description`, `tags`, `project_id`, `region` | 2.2.1 |
| `scaleway_function.this[key]` | `name`, `namespace_id`, `description`, `tags`, `runtime`, `handler`, `zip_file`, `zip_hash`, `deploy = true`, `privacy`, `min_scale`, `max_scale`, `memory_limit`, `timeout`, `http_option`, `sandbox`, `environment_variables`, `secret_environment_variables` (2.7.0), `private_network_id`, `project_id`, `region` | 2.2.x |
| `scaleway_function_domain.this["f/host"]` | `function_id`, `hostname`, `region` | 2.2.x |
| `scaleway_function_cron.this[key]` | `function_id`, `name` (2.36.0), `schedule`, `args`, `region` | 2.2.7 |
| `scaleway_function_trigger.this[key]` | `function_id`, `name`, `description`, one of `sqs` (`queue`, `project_id`, `region`), `nats` (`account_id`, `subject`, `project_id`, `region`), `region` | 2.20.0 |
| `scaleway_job_definition.this[key]` | `name`, `description`, `image_uri`, `cpu_limit`, `memory_limit`, `local_storage_capacity` (2.66.0), `startup_command`, `args`, `timeout`, `env`, `cron` (2.38.0), `secret_reference` (2.53.0), `project_id`, `region` | see left |
| `scaleway_job_trigger.this[key]` | `job_definition_id`, `name`, `cron_config` (`schedule`, `timezone`, `startup_command`, `args`), `region` | **2.93.0** |

**Provider floor `~> 2.93`** (`terraform-providers`): the argument that sets it is the resource `scaleway_job_trigger`, introduced in 2.93.0, the newest of everything used; every other argument is available in 2.84.0 or earlier. Initial release, so no major bump is caused; raising it later is a major bump (`terraform-versioning`). Alternative `~> 2.84` (without job triggers) rejected: the user approved job triggers in scope.

### D2. Deprecated surface and its replacement (all confirmed deprecated in the 2.93.0 docs)
| Deprecated | Used instead |
|---|---|
| `scaleway_container_token`, `scaleway_function_token` | `privacy = "private"` + IAM (`ContainersPrivateAccess`, `FunctionsPrivateAccess` permission sets), done by the caller |
| `scaleway_container_cron` | `scaleway_container_trigger` with a `cron` block |
| `scaleway_container.deploy` (no effect), `registry_image`, `memory_limit`, `local_storage_limit`, `health_check`, `http_option`, `domain_name`, `registry_*` outputs | `image`, `memory_limit_bytes`, `liveness_probe`/`startup_probe`, `https_connections_only`, `public_endpoint`/`private_endpoint` |
| `scaleway_job_definition.command` | `startup_command` + `args` |
| `sqs.queue` of `scaleway_container_trigger`, `nats.account_id` of the container trigger, `namespace_id` of the function SQS trigger | `queue_url`/`endpoint`, `server_urls`/`credentials_file_content`, `queue` |
| Namespace `registry_endpoint`, `registry_namespace_id` outputs | not exposed |
`scaleway_function.deploy` is **not** deprecated (default `false`, waits for deployment): the module always sets `deploy = true`, since a function without a deploy never runs; it is not an input. `scaleway_function_cron` is not deprecated and is kept.

### D3. Input contract (14 inputs, only `name` required)
- Common: `project_id` (UUID or `null`), `region` (or `null`), `name` (string, namespace names), `tags` (`list(string)`, default `[]`, `key=value`).
- Containers: `containers` (`map(object)`, key = container name), `container_secret_environment_variables` (`map(map(string))`, **sensitive**, keyed like `containers`), `container_triggers` (`map(object)`), `container_trigger_credentials` (`map(object)`, **sensitive**, keyed like `container_triggers`).
- Functions: `functions` (`map(object)`), `function_secret_environment_variables` (**sensitive**), `function_crons`, `function_triggers`.
- Jobs: `jobs` (`map(object)`), `job_triggers`.
- Container object: `image` (required), `description`, `tags`, `port`, `cpu_limit` (mvCPU), `memory_limit_mb`, `min_scale`, `max_scale`, `timeout`, `privacy` (`"private"`), `protocol` (`"http1"`), `https_connections_only` (`true`), `sandbox` (`"v2"`), `private_network_id` (regional ID `fr-par/<uuid>`), `public_endpoint` (`false`; sent as `enable_default_public_endpoint`; the private endpoint is enabled exactly when `private_network_id` is set), `command`, `args`, `environment_variables`, `registry_sha256`, `liveness_probe`, `startup_probe` (each `{ tcp, http_path, failure_threshold, interval, timeout }`), `scaling_option` (one of three thresholds), `domains` (`list(string)`, `[]`).
- Function object: `runtime`, `handler`, `zip_file` (all required), `zip_hash` (`null` = `filesha256(zip_file)`), `description`, `tags`, `privacy` (`"private"`), `min_scale`, `max_scale`, `memory_limit_mb`, `timeout`, `http_option` (`"redirected"`), `sandbox` (`"v2"`), `private_network_id`, `environment_variables`, `domains`.
- Job object: `image_uri` (required), `description`, `cpu_limit` (`140`), `memory_limit_mb` (`256`), `local_storage_capacity` (`5120`), `startup_command`, `args`, `timeout`, `environment_variables`, `cron` (`{ schedule, timezone }`), `secret_references` (`list({ secret_id, secret_version, file, environment })`).
- Triggers: `container_triggers[*]` = `{ container, description, tags, destination = { http_path, http_method }, cron | sqs | nats }`; `function_triggers[*]` = `{ function, description, sqs | nats }`; `function_crons[*]` = `{ function, schedule, args = "{}" }`; `job_triggers[*]` = `{ job, schedule, timezone, startup_command, args }`. Trigger and cron names default to the map key.
- The secret-bearing values are separate inputs (instead of a sensitive field inside the object) so the whole `containers` map stays readable in plans and a `sensitive` flag does not hide unrelated changes; the rdb pattern `user_passwords` keyed like `users` is reused.

### D4. Secure defaults
- `privacy = "private"` on containers and functions: the provider default for containers is `public`, the module overrides it; function `privacy` is required by the provider, the module defaults it.
- HTTPS only: `https_connections_only = true` (containers), `http_option = "redirected"` (functions).
- `sandbox = "v2"` on both products (valid values `v1`, `v2`).
- Private network first, public endpoint opt-in (cross-module C1/C2): a container is reachable on the internet only with `public_endpoint = true` (default `false`, even when `privacy = "private"` which then still requires an IAM token); `private_network_id` gives it a private endpoint. Validation: `private_network_id == null && !public_endpoint` is rejected ("attach a private network or set public_endpoint = true"). Functions have no endpoint switch in the provider; their guard is `privacy`. The private network stays a per-resource attribute inside the maps (module-level `private_network` object of the family does not apply: each container/function may sit on another network).
- `min_scale` defaults to the provider default (0, billed only when executed); no module input forces always-on.
- Jobs: no secret environment form exists in the provider; `secret_references` (Secret Manager, `secret_version` defaulting to `latest`) is the supported path, and `environment_variables` are documented as non-secret.
- Network exposure check, secret-like env names check: see D7.

### D5. What lands in state
| Item | State | Note |
|---|---|---|
| `container_secret_environment_variables`, `function_secret_environment_variables` | Yes, sensitive | No `*_wo` argument exists (2.93.0). `DEVIATION(terraform-security)`, listed in `SECURITY.md`; steer consumers to Secret Manager. |
| `container_trigger_credentials` (SQS `access_key`/`secret_key`, NATS `credentials_file_content`) | Yes, sensitive | Same deviation; use a dedicated least-privilege MNQ credential. |
| `jobs[*].secret_references` | IDs only | Value stays in Secret Manager, never in state. |
| Plain `environment_variables`, endpoints, IDs | Yes, not secret | |
**Schema evidence (S4)**: provider `scaleway/scaleway` tag `v2.93.0` (commit `28f9ca834ac3fa5c5af0bc4d1a7f591c43109be1`, shallow clone), `grep -rniE 'WriteOnly|_wo\b' internal/services/container internal/services/function internal/services/jobs` (non-test files) returns no match, while the same grep finds write-only arguments in `secret/version.go` (`data_wo`), `rdb`, `redis`, `mongodb`, `iam` and others. `secret_environment_variables` is `TypeMap, Sensitive` with `DiffSuppressFunc: dsf.CompareArgon2idPasswordAndHash` (`container.go:112-123`), the trigger credentials are plain `Sensitive` strings. Hence the `DEVIATION(terraform-security)` is real; it is re-checked at each provider floor raise.
Inputs are sensitive, not ephemeral (an ephemeral value cannot feed a non-write-only argument). Outputs never expose secrets or credentials.

### D6. No perpetual diff
- Unset optional arguments send `null`, never `""`, `{}` or `[]` (`length(x) > 0 ? x : null`), so `Optional+Computed` attributes (`port`, `min_scale`, `max_scale`, `cpu_limit`, `timeout`) keep the server value.
- `memory_limit_mb` is converted to `memory_limit_bytes = mb * 1000 * 1000`, the unit the provider reads back (`scw.MB`); Phase C confirms an empty second plan.
- `zip_hash` defaults to `filesha256(zip_file)`: stable while the file is unchanged, a content change redeploys.
- `private_network_id` must be the regional form `<region>/<uuid>` (what `scaleway_vpc_private_network.id` returns): the provider reads it back with `regional.NewID(...)` (`container.go:544`, `function.go:353`), so only that form is accepted and the read-back never diffs; a bare UUID is rejected by validation.
- Secret environment variables: provider 2.53.0 and 2.54.0 fixed state handling; verified empty in Phase C.
- `for_each` keys are the user keys (stable); domains use `"<owner>/<hostname>"`.
- Sandbox is always sent (never left `null`) so a server-side default change does not diff.

### D7. Validations, preconditions, checks (every item has a scenario in the specs)
Validations (variable level): `project_id` UUID; `region` is `fr-par`, `nl-ams` or `pl-waw` (read from the `region=` choices of `scw container|function|jobs ... list --help`: Containers also offer `it-mil`, Functions and Jobs do not, so the module accepts the intersection); `name` regex; map keys of every resource map (`^[a-z][a-z0-9-]{0,62}$`); `privacy`; `sandbox`; `protocol`; `http_option`; `tags` (and every `tags` of a resource) are `key=value` strings; `private_network_id` is `<region>/<uuid>`; `min_scale <= max_scale`; `memory_limit_mb`/`cpu_limit` positive; scaling option at most one threshold; probe has exactly one of `tcp = true` or `http_path`; `domains` look like hostnames; trigger/cron references an existing container/function/job; trigger has exactly one source; credential and secret-variable keys exist in their resource map; `http_method` enum; cron schedule has five fields; `timezone` non-empty; job timeout Go duration; `secret_references` has exactly one of `file` (absolute) or `environment`; `function_crons[*].args` valid JSON; `runtime` and `handler` non-empty; a container has `public_endpoint = true` or a `private_network_id`.
Preconditions: `scaleway_container_trigger.this` requires `container_trigger_credentials[key]` with `sqs_access_key` and `sqs_secret_key` for an `sqs` trigger, `nats_credentials` for a `nats` trigger.
Checks (`checks.tf`): `plaintext_http` (a container with `https_connections_only = false` or a function with `http_option = "enabled"`); `public_exposure` (a container with `privacy = "public"` and `public_endpoint = true`, or a function with `privacy = "public"`); `secret_like_environment_variables` (a plain environment variable name matching `SECRET|PASSWORD|PASSWD|TOKEN|KEY|CREDENTIAL` case-insensitively, or a secret-like `name=value` / `"name": "value"` in container `command`/`args`, job `startup_command`/`args`, `job_triggers[*].args`/`startup_command` and `function_crons[*].args`; use secret variables or Secret Manager).

### D8. Layout
`main.tf` (header index + the two namespaces), `containers.tf`, `functions.tf`, `jobs.tf`, `locals.tf` (flattened domains and the namespace gate), `checks.tf`, `versions.tf`, `variables.tf`, `outputs.tf`, no `data.tf`. Each namespace uses `for_each = length(var.x) > 0 ? toset([var.name]) : toset([])` (no `count`, per the module standards), so the address is `scaleway_container_namespace.this[<name>]` and consumers read it through outputs (`one(values(...))`); the namespace `name` is `var.name` for both products (distinct resource types, so no clash).

### D9. Outputs
`project_id`, `container_namespace_id`, `containers` (map: `id`, `name`, `public_endpoint`, `private_endpoint`, `status`), `container_domains`, `container_triggers` (ids), `function_namespace_id`, `functions` (`id`, `name`, `domain_name`), `function_domains`, `function_crons`, `function_triggers`, `jobs` (`id`, `name`), `job_triggers`. Each element also carries `region`; namespace regions are not separate outputs (`containers[*].region`, `functions[*].region`). Endpoints are `public_endpoint` / `private_endpoint` strings or `null`. Absent groups are `{}` or `null` (namespace ids), never an error.

### D10. Migration
None: new module, `moved` blocks do not apply. Later address renames need `moved` blocks (`terraform-state`).

### D11. Tests, CI and documentation (`terraform-testing`, `terraform-repo-gitlab-ci`, `terraform-repo-mise`, `terraform-providers`)
No `DEVIATION(terraform-testing)` is needed: the module talks to a server, so it ships the full integration fixture.
- **Unit suite**: `tests/main.tftest.hcl`, `mock_provider "scaleway"`, `command = plan` only: a rejected-input run per validation, per precondition and per check, outputs, conditional namespaces. `zip_file` points to any existing file of the repository (`filesha256` needs a readable file; the mock never reads it).
- **Integration fixture** `tests/integration/`: `versions.tf`, `providers.tf`, `main.tf` (`source = "../.."`), `outputs.tf`, and `run.sh` (bash, `set -euo pipefail`, `trap cleanup EXIT INT TERM`, state and plan in a `mktemp` directory, no credential in argv or logs; pattern of `gitlab-management/tests/integration/run.sh`).
  - Lean scenario, every name `tfmod-serverless-it-<CI_PIPELINE_ID or epoch>` (S3), tag `purpose=module-test`, fr-par, smallest sizes, `min_scale = 0`: one private container with a public endpoint (reachable only with a token), one function from a zip built by `hashicorp/archive`, one job with a `job_trigger` (yearly schedule, never fires during the run), and a Secret Manager secret whose value is written with `data_wo` and referenced by the job.
  - **Blocker 1 (no owner key in a workload)**: the fixture creates a dedicated IAM application, a policy with `ContainersPrivateAccess` and `FunctionsPrivateAccess` scoped to the sandbox project, and an API key for it; only that key's secret is used for the authenticated smoke call, from `tofu output` into a shell variable and to `curl` through `--config -` on stdin. The owner key never reaches a container, function, job or request. The IAM objects, their state and the key are fixture-only and are destroyed with it. (S6 respected: nothing is created outside the fixture, and no `*_LEAST` key is created.)
  - **Trusted images pinned by digest**: container `docker.io/nginxinc/nginx-unprivileged@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6` (`stable-alpine-slim`; published by NGINX Inc, runs as non-root, listens on 8080, no shell needed, multi-arch index incl. amd64, so the server-side pull is reproducible); job `docker.io/library/alpine@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf` (Docker Official Image `3.24.4`). A tag is never used in the fixture or examples; the README recommends digest-pinned `image`/`image_uri` for consumers. Should the API reject `image@sha256`, the fallback is the tag plus `registry_sha256`, recorded in Phase C.
  - **Secret-leak assertions (S1)**: a random sentinel (`od -N16 /dev/urandom`, never in argv, never printed) is used (a) as a container secret environment variable (expected in state, `DEVIATION(terraform-security)`): the run proves it is absent from the stdout/stderr of plan, apply and show (`grep -qF -f` on files, `set +x`); (b) as the Secret Manager payload (`data_wo`) read by the job: the run proves it is absent from `tofu show -json <planfile>` and from `tofu state pull`; the JSON is never printed. Finding recorded while implementing: with a `sensitive` and `ephemeral` root variable the saved plan file still holds the value, inside the provider-private part (`_new_extra_shim`) of the planned `scaleway_secret_version` (OpenTofu 1.13.10 and Terraform 1.17.2; the same config with the variable not wired to `data_wo` has no hit), a provider artifact outside the module. The plan file is therefore not asserted clean for that sentinel; it stays in a `0700` temporary directory, is never uploaded and is removed on exit.
  - Server-side assertions with `scw` (credentials read from the environment): container and function `ready`, `privacy private`, sandbox `v2`, `https_connections_only`/`http_option redirected`, job definition and trigger present; an unauthenticated request to the container and function endpoints is rejected (401/403), a request with `X-Auth-Token` of the dedicated key succeeds (2xx). Then `plan -detailed-exitcode` must exit 0, `destroy` runs (a failed destroy fails the run and prints the leftover listing, S2), and a listing by prefix (containers, functions, jobs, secrets, IAM applications) must be empty; the leftover check only lists, it never deletes by prefix.
- **Default container shape proven live**: the fixture has `internal` (no `public_endpoint`, a Private Network: the module default, private endpoint only) next to `app` (`public_endpoint = true`, the smoke-call target); run.sh asserts `internal` is `ready` with a private endpoint and no public one. A positive control (a sentinel planted in a plain file and in a zip must be found, a clean zip must not) runs before anything is created, and every plan-archive member except `tfplan` is searched for both sentinels.
- **Modes**: `MODE=owner` with `SCW_ACCESS_KEY`/`SCW_SECRET_KEY`/`SCW_DEFAULT_PROJECT_ID`; `MODE=least` with `SCW_ACCESS_KEY_LEAST`/`SCW_SECRET_KEY_LEAST`: unset in this environment, so it prints `SKIPPED` (S6). The permission sets the module needs are in `SECURITY.md`: `ContainersFullAccess`, `FunctionsFullAccess`, `ServerlessJobsFullAccess`, `ProjectReadOnly`. `SecretManagerReadOnly` is dropped: the 2.93.0 permission-set description is "Read access to Secret Manager" (metadata; plaintext is `SecretManagerSecretAccess`), the module only passes secret IDs and never reads them, so it does not need it. The fixture-only extras (secret, private network, IAM) are documented as owner-only.
- **mise**: `trivy`, `scw` pins (exact, `terraform-repo-mise`); `[tasks.test]`, `[tasks.test-integration]`, `[tasks.scan]`.
- **CI (A7)**, GitLab `.gitlab/release.yml`: `validate:opentofu` also runs the unit suite (`tofu test`, as in gitlab-management; no separate job), `validate:terraform`, new `validate:examples` (`tofu init -backend=false && tofu validate` in every `examples/*` directory), `validate:tflint`, new `security:trivy` (`trivy config` with `.trivyignore.yaml` and `trivy fs`, image tag = the exact mise pin via `TRIVY_VERSION`), all in the `create:release` `needs:`; `.gitlab/integration.yml` (`test:integration:scaleway`, `when: never` unless `SCW_ACCESS_KEY`, `SCW_SECRET_KEY`, `SCW_DEFAULT_PROJECT_ID` are set; release tags and schedules; `resource_group: scaleway-sandbox`; `timeout: 45m`, well above create plus destroy; tofu and `scw` installed with SHA-256 verification; optional `needs` of `create:release`). GitHub `ci.yml` and `release.yml` mirror: unit suite in the OpenTofu job, an examples job and a trivy job, listed in `create-release.needs`. Findings of trivy are fixed or justified in `.trivyignore.yaml` (path-scoped, with reason).
- **Examples** (A3): provider block only in `examples/<name>/providers.tf`; `versions.tf`, `main.tf`, `outputs.tf` as well.
- **Docs**: `TESTING.md` (suites, modes, costs, local run, sandbox variables, known limitation); README compatibility table with versions and date (A4), filled in Phase C.
- **Known limitation (v1.0.0)**: SQS/NATS triggers and real custom domains are unit-tested only (they need MNQ credentials and an owned DNS zone); `TESTING.md` records it.

## Risks / Trade-offs

- Secrets in state for env vars and trigger credentials → sensitive, documented, steer to Secret Manager; no alternative in provider.
- `memory_limit_mb` unit conversion or `private_network_id` format could diff → the fixture's and `examples/complete`'s `plan -detailed-exitcode` are the gate; fix in the module if not empty.
- A function applied with `deploy = true` waits for the deployment (slower apply) → accepted, it is the only working mode.
- Disabling the default public endpoint on a container that only has a custom domain may be rejected by the API → behaviour confirmed in Phase C by `examples/complete`; validation only forbids "no endpoint at all".
- One module for three products widens the blast radius of a provider floor raise → acceptable, one release train.
- Job trigger and inline job cron overlap (both schedule) → inline cron is the simple single-schedule form, `job_triggers` the multi-schedule/override form; documented in README.

## Open Questions

- Exact minimum `local_storage_capacity` and valid `cpu_limit`/`memory_limit` pairs for jobs: left to the API (README links the Scaleway tables); defaults (140 mvCPU, 256 MB, 5120 MiB) come from the provider docs example and are confirmed in Phase C.
