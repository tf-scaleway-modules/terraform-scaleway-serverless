# Tasks

Every group runs `tofu fmt -recursive`, `tofu validate` and `tofu test` before its boxes are ticked; fetch `terraform-code-style`, `terraform-variables`, `terraform-outputs` and `terraform-testing` from the `terraform` store before writing HCL, and flag deviations with `DEVIATION(<spec-id>)`.

## 1. Skeleton and common contract

- [x] 1.1 `versions.tf`: `required_version >= 1.11.0`, `scaleway/scaleway ~> 2.93`; verify `tofu init -backend=false && tofu validate` and `terraform init -backend=false && terraform validate` pass.
- [x] 1.2 `variables.tf` common inputs (`project_id`, `region`, `name`, `tags` with `key=value` validation); `main.tf` header index and both namespaces (`for_each` over a one-element set); `locals.tf` gates; verify `tests/main.tftest.hcl` runs: only `name` plans nothing, rejected `project_id`, `region`, `name`, `tags`, resource key.
- [x] 1.3 `outputs.tf` skeleton (`project_id`, namespace IDs) and `checks.tf` header; verify the "nothing requested" test run (all maps `{}`, IDs `null`).

## 2. Containers

- [x] 2.1 Variables `containers`, `container_secret_environment_variables`, `container_triggers`, `container_trigger_credentials` with every validation of the containers spec (including `public_endpoint`/`private_network_id`, regional network ID, tags); verify one rejected-input test run per validation.
- [x] 2.2 `containers.tf`: `scaleway_container.this` (`enable_default_public_endpoint = public_endpoint`, `enable_private_endpoint = private_network_id != null`), `scaleway_container_domain.this`, `scaleway_container_trigger.this` with null-for-unset, MB to bytes, `dynamic` probe/scaling/source blocks and the credential preconditions; verify tests for the minimal container, memory conversion, private-only container, domain, cron trigger, and `expect_failures` for SQS and NATS without credentials.
- [x] 2.3 Outputs `containers` (with `region`), `container_domains`, `container_triggers` (no secret); verify test asserts on endpoints.

## 3. Functions

- [x] 3.1 Variables `functions`, `function_secret_environment_variables`, `function_crons`, `function_triggers` with validations (including regional network ID and tags); verify rejected-input runs.
- [x] 3.2 `functions.tf`: `scaleway_function.this` (`deploy = true`, lazy `zip_hash` default `filesha256`), `scaleway_function_domain.this`, `scaleway_function_cron.this`, `scaleway_function_trigger.this`; verify tests for minimal function, explicit hash, domain, cron default args, SQS and NATS triggers.
- [x] 3.3 Outputs `functions` (with `region`), `function_domains`, `function_crons`, `function_triggers`; verify output assertions.

## 4. Jobs

- [x] 4.1 Variables `jobs`, `job_triggers` with validations; verify rejected-input runs (sizes, timeout format, cron, secret reference target, unknown job).
- [x] 4.2 `jobs.tf`: `scaleway_job_definition.this` (`dynamic` `cron` and `secret_reference`, `startup_command` never `command`), `scaleway_job_trigger.this`; verify tests for defaults, secret as variable and file, trigger.
- [x] 4.3 Outputs `jobs`, `job_triggers`; verify output assertions.

## 5. Checks and security docs

- [x] 5.1 `checks.tf`: `public_exposure` and `secret_like_environment_variables` (env names, container `command`/`args`, job `startup_command`/`args`, job trigger `args`, function cron `args`); verify one test run each, including the argument cases, and a clean run that does not warn.
- [x] 5.2 `SECURITY.md` rewritten for this module: state table, `DEVIATION(terraform-security)` with the schema evidence (provider `v2.93.0`, commit `28f9ca8`, `WriteOnly` search over container/function/jobs found nothing), least-privilege permission sets (`ContainersFullAccess`, `FunctionsFullAccess`, `ServerlessJobsFullAccess`, `ProjectReadOnly`; `SecretManagerReadOnly` not needed), fixture-only IAM; verify against `variables.tf`.
- [x] 5.3 Static check that no deprecated resource or argument is used: `grep -nE 'container_token|function_token|container_cron|registry_image|health_check|\bcommand\b' *.tf` finds nothing outside variable names and comments.

## 6. Examples and README

- [x] 6.1 `examples/minimal` (one private container, `public_endpoint = true`, digest-pinned image) with `versions.tf`, `providers.tf`, `main.tf`, `outputs.tf`, README; verify `tofu init -backend=false && tofu validate` and the terraform equivalent.
- [x] 6.2 `examples/complete` (same files) using every feature: container (private network, probes, scaling, cron trigger), function (zip via `archive`, cron), job (cron, Secret Manager reference with `data_wo`, job trigger); names prefixed `tfmod-serverless-it`, tag `purpose=module-test`; digest-pinned images; verify validate on both tools.
- [x] 6.3 `README.md` rewritten (features, usage, provider floor and the argument that sets it, secure defaults, what lands in state, digest-pinning recommendation, known limitations, `BEGIN_TF_DOCS`/`END_TF_DOCS`) and the **compatibility table** (fixture, `examples/minimal`, `examples/complete`: provider, OpenTofu, Terraform, applied or validated, date, result); verify `pre-commit run -a` leaves no diff.

## 7. Integration suite, CI and TESTING.md

- [x] 7.1 `tests/integration/` (`versions.tf`, `providers.tf`, `main.tf`, `outputs.tf`, `run.sh`): lean fixture with a dedicated IAM application, policy and API key for the smoke call, digest-pinned images, Secret Manager `data_wo` secret, sentinel assertions (S1), `trap cleanup EXIT INT TERM`, unique prefix, list-only leftover check, `SKIPPED` least mode; verify `bash -n`, `shellcheck`, `tofu validate`.
- [x] 7.2 `mise.toml`: `trivy` and `scw` exact pins; `[tasks.test]`, `[tasks.test-integration]`, `[tasks.scan]`; `.trivyignore.yaml`; verify `mise run test`, and `mise run test-integration` without keys fails with the missing-variable message.
- [x] 7.3 CI: `validate:opentofu` runs `tofu test`; new `validate:examples` and `security:trivy` (image tags equal to mise pins through `.gitlab/global.yml` variables); `.gitlab/integration.yml` with `test:integration:scaleway` included from `.gitlab-ci.yml`; all in `create:release` `needs:` (integration optional); GitHub `ci.yml`/`release.yml` mirror; the kit is the one of scaleway-redis (pre-commit: fmt, docs, tflint); verify YAML parses, tags equal pins, `pre-commit run -a` passes.
- [x] 7.4 `TESTING.md` (unit suite, integration suite and modes, costs, local run, sandbox variables, known limitation: SQS/NATS triggers and real custom domains are unit-tested only in v1.0.0).

## 8. Verification

- [x] 8.1 Run and report with exit codes: `tofu fmt -check -recursive`; `tofu init -backend=false && tofu validate` (root, every example, `tests/integration`); `terraform init -backend=false && terraform validate` (root, examples); `tflint --init && tflint --recursive`; `tofu test`; `trivy config .` and `trivy fs .`; `bash -n` and `shellcheck` on scripts; `pre-commit run -a`; `mise run spec-validate`.
- [x] 8.2 **Real-account test (Phase C, approved)**, fr-par, smallest sizes, keys from `mise.local.toml` (never printed): (a) `mise run test-integration` (owner; least prints SKIPPED); (b) `examples/complete`: apply, `plan -detailed-exitcode` == 0, destroy; after each run list the remaining resources with `scw` by prefix (must be empty); fix the module when a second plan is not empty; fill the README compatibility table with the real versions and date.
- [x] 8.3 Commit subject (the CHANGELOG line): `Create Scaleway Serverless Containers, Functions and Jobs, private by default, with crons, triggers, custom domains and Secret Manager references`; `mise run changelog` runs at release, not now. The maintainer commits; nothing is committed or pushed by the change.

## Workflow follow-up

- Archive the change after review and the Phase C result (`/openspec-archive-change`).
