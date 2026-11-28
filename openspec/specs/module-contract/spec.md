# module-contract Specification

## Purpose
Supported tool and provider versions, common inputs, defaults, outputs, state exposure and plan-time warnings shared by the Containers, Functions and Jobs parts of the module.

## Requirements

### Requirement: Supported tool and provider versions
The module SHALL declare `required_version = ">= 1.11.0"` and `scaleway/scaleway` with `~> 2.93` in `versions.tf`, because `scaleway_job_trigger` exists from provider 2.93.0. Both OpenTofu and Terraform SHALL accept it; no tool-specific construct is used.

#### Scenario: Older OpenTofu or Terraform
- **WHEN** the module is initialised with OpenTofu or Terraform older than 1.11.0
- **THEN** initialisation fails on the `required_version` constraint

#### Scenario: Older provider locked by the caller
- **WHEN** the caller's lock file pins `scaleway/scaleway` 2.92.1
- **THEN** `init` fails until the caller runs `init -upgrade`

#### Scenario: Terraform consumer
- **WHEN** the module and each example are initialised with `terraform init -backend=false` and checked with `terraform validate`
- **THEN** validation succeeds, exactly as with OpenTofu

### Requirement: No provider or backend configuration
The module SHALL NOT contain a `provider` or `backend` block; the caller configures the Scaleway provider (credentials, region, project).

#### Scenario: Caller owns the provider
- **WHEN** a caller uses the module
- **THEN** the provider configuration comes from the caller and the module only declares `required_providers`

### Requirement: Inputs and defaults
The module SHALL expose 14 inputs, of which only `name` is required: `project_id` and `region` default to `null`, `tags` to `[]`, and `containers`, `container_secret_environment_variables`, `container_triggers`, `container_trigger_credentials`, `functions`, `function_secret_environment_variables`, `function_crons`, `function_triggers`, `jobs`, `job_triggers` to `{}`.

#### Scenario: Only the name set
- **WHEN** the caller sets only `name`
- **THEN** the plan creates no resource

#### Scenario: Missing name
- **WHEN** the caller omits `name`
- **THEN** the configuration is rejected because the variable has no value

#### Scenario: Wrong type
- **WHEN** the caller passes a map to `tags` or a string to `containers`
- **THEN** the configuration is rejected with a type error

### Requirement: Common input validation
`project_id`, when set, SHALL be a lowercase UUID; every `tags` input SHALL be `key=value` strings; `region`, when set, SHALL be `fr-par`, `nl-ams` or `pl-waw` (the regions where Containers, Functions and Jobs are all offered); `name` SHALL start with a letter, contain only letters, digits and hyphens and be at most 63 characters; every key of `containers`, `functions`, `jobs` and of every trigger or cron map SHALL match `^[a-z][a-z0-9-]{0,62}$`.

#### Scenario: Invalid project ID
- **WHEN** `project_id = "1234"`
- **THEN** the plan is rejected with "Project ID must be a valid UUID format."

#### Scenario: Invalid region
- **WHEN** `region = "Paris"`
- **THEN** the plan is rejected naming `fr-par`, `nl-ams` and `pl-waw`

#### Scenario: Region without every product
- **WHEN** `region = "it-mil"` (Containers only, per `scw container container list --help` versus `scw function function list --help` and `scw jobs definition list --help`)
- **THEN** the plan is rejected naming the three accepted regions

#### Scenario: Invalid name
- **WHEN** `name = "1-app"` or `name` is longer than 63 characters
- **THEN** the plan is rejected naming the name rules

#### Scenario: Malformed tag
- **WHEN** `tags = ["production"]`
- **THEN** the plan is rejected naming the `key=value` form

#### Scenario: Invalid resource key
- **WHEN** `containers = { "My_App" = { image = "nginx:latest" } }`
- **THEN** the plan is rejected naming the key rules

### Requirement: Secure defaults
Containers and functions SHALL default to `privacy = "private"`, HTTPS-only access and sandbox `v2`; the module SHALL expose no input that creates a public resource without an explicit opt-in (`privacy = "public"`; for containers also `public_endpoint = true`, default `false`).

#### Scenario: Default container
- **WHEN** a container sets only `image` and `public_endpoint = true`
- **THEN** it is created with `privacy = "private"`, `https_connections_only = true` and `sandbox = "v2"`

#### Scenario: Default function
- **WHEN** a function sets only `runtime`, `handler` and `zip_file`
- **THEN** it is created with `privacy = "private"`, `http_option = "redirected"` and `sandbox = "v2"`

### Requirement: No deprecated provider surface
The module SHALL NOT use `scaleway_container_token`, `scaleway_function_token`, `scaleway_container_cron`, nor the arguments `deploy` (containers), `registry_image`, `memory_limit` (containers), `health_check`, `http_option` (containers) and `command` (jobs) that the 2.93.0 documentation marks deprecated.

#### Scenario: Static check
- **WHEN** the module source is searched for the deprecated resource types and arguments
- **THEN** none is found

### Requirement: What lands in state
Container and function `secret_environment_variables` and SQS/NATS trigger credentials SHALL come from separate `sensitive` inputs and be listed in `SECURITY.md` ("what lands in state") as `DEVIATION(terraform-security)`, since the provider has no write-only argument. Outputs SHALL NOT expose them.

#### Scenario: Secret inputs are sensitive
- **WHEN** a plan shows a container with a secret environment variable
- **THEN** the value is redacted in the plan and absent from every output

#### Scenario: Documented
- **WHEN** `SECURITY.md` is read
- **THEN** it lists each state-resident secret, its mitigation and the Secret Manager alternative

#### Scenario: Schema evidence
- **WHEN** the deviation is reviewed
- **THEN** `SECURITY.md` and `design.md` cite the provider tag, commit and the `WriteOnly` search over `internal/services/{container,function,jobs}` that found no write-only argument

### Requirement: Output contract
The module SHALL output `project_id`, `container_namespace_id`, `containers`, `container_domains`, `container_triggers`, `function_namespace_id`, `functions`, `function_domains`, `function_crons`, `function_triggers`, `jobs` and `job_triggers`; a group without resources SHALL output `{}` (namespace IDs `null`).

#### Scenario: Nothing requested
- **WHEN** the module is applied with only `name`
- **THEN** every map output is `{}` and both namespace IDs are `null`

#### Scenario: Endpoints exposed
- **WHEN** a container is created
- **THEN** `containers[<key>]` holds `id`, `name`, `public_endpoint`, `private_endpoint` and `status`

### Requirement: Plan-time warnings
The module SHALL warn with `check` blocks, never fail, on public exposure (`public_exposure`), on plain HTTP accepted (`plaintext_http`) and on secret-like names or values in plain environment variables, container `command`/`args`, job `startup_command`/`args`, job trigger `args`, function cron `args` and container trigger cron `body` and `headers` (`secret_like_environment_variables`).

#### Scenario: Public exposure
- **WHEN** a container sets `privacy = "public"` and `public_endpoint = true`, or a function sets `privacy = "public"`
- **THEN** the `public_exposure` check warns and names it

#### Scenario: Secret-like variable
- **WHEN** `environment_variables = { DB_PASSWORD = "x" }` is set on a container, function or job
- **THEN** the `secret_like_environment_variables` check warns and points to the secret variables or Secret Manager

#### Scenario: Secret-like argument
- **WHEN** a container `args` holds `--password=hunter2`, a `function_crons` `args` holds `{"token": "x"}`, or a `job_triggers` `args` holds `--api-key=x`
- **THEN** the `secret_like_environment_variables` check warns

#### Scenario: Plain HTTP
- **WHEN** a container sets `https_connections_only = false` or a function sets `http_option = "enabled"`
- **THEN** the `plaintext_http` check warns and names it

#### Scenario: Secret-like trigger header or body
- **WHEN** a container trigger cron has `headers = { X-Api-Key = "abc" }` or a body holding `"password": "x"`
- **THEN** the `secret_like_environment_variables` check warns

#### Scenario: Clean configuration
- **WHEN** no resource is public and no plain variable has a secret-like name
- **THEN** neither check warns

### Requirement: Empty second plan
After a successful apply, a second `plan` SHALL be empty: optional arguments are sent as `null` when unset, and the unit conversion and hash defaults match what the provider reads back.

#### Scenario: Second plan
- **WHEN** `examples/complete` is applied and planned again
- **THEN** the plan reports no changes (exit code 0 with `-detailed-exitcode`)

### Requirement: Unit suite and CI
The repository SHALL have `tests/main.tftest.hcl` (mock provider, `command = plan` only) with a rejected-input run per validation and precondition and a run per check, and CI SHALL run it on every pull request inside the OpenTofu validate job (GitHub Actions), listed in the release `needs`.

#### Scenario: Unit job missing
- **WHEN** the workflow's OpenTofu job does not run `tofu test`
- **THEN** the workflow is non-compliant and the test is added to a job listed in the release job `needs`

#### Scenario: Unit suite needs no account
- **WHEN** `tofu test` runs without Scaleway credentials
- **THEN** it passes using the mock provider

### Requirement: Integration suite
`tests/integration/` SHALL hold a runnable root fixture (with `providers.tf`) and `run.sh` that applies, asserts server-side, requires an empty second plan, destroys on every exit and lists leftovers by prefix `tfmod-serverless-it-<GitHub run ID or epoch>`. `mise run test-integration` and the `integration` GitHub workflow run it (never on pull requests); the workflow runs no test unless `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` and `SCW_DEFAULT_PROJECT_ID` are set.

#### Scenario: Least-privilege keys absent
- **WHEN** `SCW_ACCESS_KEY_LEAST` or `SCW_SECRET_KEY_LEAST` is unset
- **THEN** the least run prints `SKIPPED` and the task still succeeds on the owner run

#### Scenario: CI without credentials
- **WHEN** the secrets of the `scaleway-sandbox` environment are not set
- **THEN** the `integration` workflow prints `SKIPPED` and runs no test

#### Scenario: Failure mid-run
- **WHEN** an assertion fails after the apply
- **THEN** the exit trap destroys everything created and the run exits non-zero

#### Scenario: Secret value in plan output
- **WHEN** a sentinel that must stay out of state (the Secret Manager payload) appears in `tofu show -json` of the plan or in `tofu state pull`, or any sentinel appears in the stdout/stderr of plan, apply or show
- **THEN** the run fails without printing the value

#### Scenario: No owner key in a workload
- **WHEN** the fixture makes its authenticated smoke call
- **THEN** it uses the secret of a fixture-owned IAM application limited to `ContainersPrivateAccess` and `FunctionsPrivateAccess` on the project, passed to `curl` on stdin, and the owner key reaches no workload

#### Scenario: Failed destroy
- **WHEN** the final destroy fails
- **THEN** the run deletes everything in its work directory except the state and the provider directory, exits non-zero and prints the listing of the leftovers by prefix, without deleting them

#### Scenario: Listing fails
- **WHEN** a `scw` listing call of the leftover check fails
- **THEN** the run reports that the listing failed and exits non-zero instead of reporting no leftovers

#### Scenario: Least-privilege mode
- **WHEN** the run is in `least` mode
- **THEN** the fixture has `smoke = false`, creates and lists no IAM object, makes no authenticated call, and the key is never granted `IAMManager`

#### Scenario: Interrupted run
- **WHEN** the run receives INT or TERM
- **THEN** the cleanup trap destroys what was created

### Requirement: Testing documentation
`TESTING.md` SHALL describe the unit suite, the integration suite and its modes, costs, the permission sets of the least-privilege run (also in `SECURITY.md`), and the known v1.0.0 limitation that SQS/NATS triggers and real custom domains are covered by unit tests only.

#### Scenario: Limitation recorded
- **WHEN** `TESTING.md` is read
- **THEN** it states that SQS/NATS triggers and custom domains are not applied against a real account

### Requirement: Example layout
Each directory under `examples/` SHALL contain `versions.tf`, `providers.tf`, `main.tf` and `outputs.tf`, with the only `provider` block in `providers.tf`, and `examples/minimal` and `examples/complete` SHALL pass `validate` on OpenTofu and Terraform.

#### Scenario: Provider block in main.tf
- **WHEN** an example declares `provider "scaleway"` in `main.tf`
- **THEN** it is moved to `providers.tf`

### Requirement: Compatibility table
The README SHALL contain a compatibility table naming, for the integration fixture, `examples/minimal` and `examples/complete`, the provider, OpenTofu and Terraform versions, whether each was applied or only validated, and the date.

#### Scenario: Release without applied examples
- **WHEN** a release is cut and the table has no applied row for `examples/complete` and the integration fixture
- **THEN** the release is not made until Phase C results are recorded

### Requirement: CI validation and security jobs
GitHub CI SHALL validate every `examples/*` directory (`validate-examples`) and scan the repository with trivy (`security-trivy`: `trivy config` with `.trivyignore.yaml` and `trivy fs`), the trivy version being pinned exactly in `mise.toml` and equal to the workflow pin; the jobs SHALL be listed in the release `needs`, and every finding SHALL be fixed or justified in `.trivyignore.yaml` with a reason.

#### Scenario: Example broken
- **WHEN** an example fails `tofu validate`
- **THEN** `validate-examples` fails and the release is blocked

#### Scenario: Finding without reason
- **WHEN** a finding is added to `.trivyignore.yaml` without a justification
- **THEN** the justification is added or the finding is fixed

#### Scenario: Trivy pin drift
- **WHEN** the `trivy` pin of `mise.toml` is bumped and the CI image tag is not
- **THEN** the tag is set to the `mise.toml` version in the same change
