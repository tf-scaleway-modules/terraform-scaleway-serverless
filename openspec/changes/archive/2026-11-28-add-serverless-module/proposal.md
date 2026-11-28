# Proposal: add-serverless-module

## Why

Leminnov has no module for Scaleway Serverless: every team writes its own `scaleway_container*`, `scaleway_function*` and `scaleway_job*` resources, with public-by-default exposure, deprecated arguments and secrets in plain inputs. One small module with secure defaults gives all three products the same contract. This is the initial release; the repository only holds the GitLab "Initial commit".

## What Changes

- New module `scaleway-serverless` (semver **major, initial: v1.0.0**, nothing existed before, so no input, output or address is changed or removed).
- Serverless Containers: optional namespace (created only when `containers` is not empty), containers, custom domains, and triggers (cron, SQS, NATS) through `scaleway_container_trigger`.
- Serverless Functions: optional namespace (created only when `functions` is not empty), functions deployed from a zip, custom domains, crons (`scaleway_function_cron`) and SQS/NATS triggers.
- Serverless Jobs: job definitions (inline cron, Secret Manager `secret_reference`) and `scaleway_job_trigger` (new in provider 2.93.0, hence the floor `~> 2.93`).
- Containers expose a `public_endpoint` flag (default `false`) and per-resource `private_network_id` in regional form; `tags` are validated `key=value` strings.
- The fixture creates its own IAM application and key for the authenticated smoke call, uses digest-pinned images and proves secrets stay out of plans, logs and (where write-only) state.
- Secure defaults: `privacy = "private"` (IAM token), HTTPS only, sandbox `v2`; public exposure is an opt-in that raises a `check` warning.
- Tests: a unit suite (`tofu test`, mock provider) run by CI on every merge request, and an integration fixture `tests/integration/` with `run.sh` (owner and least-privilege modes) run by `mise run test-integration` and by the CI job `test:integration:scaleway`; `TESTING.md` documents both. Examples configure the provider in `providers.tf`; the README compatibility table records which fixture and examples were applied, on which versions, and when.
- Deprecated provider resources and arguments are not used (replacements in design.md). Provider floor `scaleway/scaleway ~> 2.93`, `required_version >= 1.11.0`.
- State: `secret_environment_variables` and SQS/NATS trigger credentials have no write-only form and land in state (sensitive). They are separate sensitive inputs, documented in `SECURITY.md` as `DEVIATION(terraform-security)`; jobs use Secret Manager references, which keep the value out of state.

## Capabilities

### New Capabilities
- `module-contract`: tool/provider versions, no provider block, common inputs (`project_id`, `region`, `name`, `tags`), defaults, outputs, what lands in state, checks, empty second plan, the test suites (`TESTING.md`, unit job in CI, integration fixture), example layout and the README compatibility table.
- `containers`: namespace, containers, domains, triggers, container secrets and trigger credentials.
- `functions`: namespace, functions, domains, crons, triggers, function secrets.
- `jobs`: job definitions, inline cron, secret references, job triggers.

### Modified Capabilities
<!-- None: first release. -->

## Impact

- New files: HCL (`versions.tf`, `variables.tf`, `main.tf`, `containers.tf`, `functions.tf`, `jobs.tf`, `locals.tf`, `checks.tf`, `outputs.tf`), `tests/main.tftest.hcl`, `tests/integration/` (`main.tf`, `providers.tf`, `run.sh`), `examples/minimal`, `examples/complete` (each with `providers.tf`), README, `SECURITY.md`, `TESTING.md`, `.gitlab/integration.yml`.
- Adds repository kit (CI, pre-commit, mise, OpenSpec setup) copied from `scaleway-rdb`.
- Standards applied: `terraform-providers`, `terraform-security`, `terraform-state`, `terraform-versioning`, `terraform-module-structure`, `terraform-variables`, `terraform-outputs`, `terraform-testing`, `terraform-documentation` and the four `quality-*` specs.
- CI: `validate:opentofu` also runs `tofu test`; new `validate:examples` and `security:trivy` jobs (`.trivyignore.yaml`, trivy pinned in `mise.toml`), all in the `create:release` `needs:` (GitLab) and mirrored in the GitHub `ci.yml`/`release.yml`; new `.gitlab/integration.yml` included from `.gitlab-ci.yml`.
- Real-account test (Phase C, user-approved): `tests/integration/run.sh` in owner mode and `examples/complete` applied in fr-par, all destroyed after the run.
- Known limitation for v1.0.0: SQS/NATS triggers and real custom domains are covered by unit tests only (they need Messaging/Queuing resources and a DNS zone); recorded in `TESTING.md`.
