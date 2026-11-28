# jobs Specification

## Purpose
Create Serverless Job definitions with an optional inline cron and Secret Manager references, and extra schedules through job triggers.

## Requirements

### Requirement: Job definition
For each entry of `jobs` the module SHALL create a `scaleway_job_definition` named after the map key from `image_uri`, with `cpu_limit` (default 140), `memory_limit_mb` (default 256, sent as `memory_limit`), `local_storage_capacity` (default 5120), `startup_command`, `args`, `timeout` and `environment_variables` (sent as `env`), and no namespace.

#### Scenario: Minimal job
- **WHEN** `jobs = { etl = { image_uri = "docker.io/alpine:latest" } }`
- **THEN** a definition `etl` is planned with the default sizes and no cron

#### Scenario: No jobs
- **WHEN** `jobs = {}`
- **THEN** no job resource is planned

### Requirement: Job input validation
The module SHALL reject non-positive `cpu_limit`, `memory_limit_mb` and `local_storage_capacity`, a `timeout` that is not a Go duration (such as `2h30m`), a `cron` with a schedule that does not have five fields or an empty `timezone`.

#### Scenario: Non-positive size
- **WHEN** `cpu_limit = 0`
- **THEN** the plan is rejected

#### Scenario: Invalid timeout
- **WHEN** `timeout = "ten minutes"`
- **THEN** the plan is rejected naming the Go duration format

#### Scenario: Invalid cron
- **WHEN** `cron = { schedule = "* *", timezone = "Europe/Paris" }` or an empty timezone
- **THEN** the plan is rejected

### Requirement: Secret Manager references
`secret_references` SHALL create `secret_reference` blocks with `secret_id`, `secret_version` (default `latest`) and exactly one of an absolute `file` path or an `environment` variable name, so a secret value never reaches the module state.

#### Scenario: Secret as variable
- **WHEN** `secret_references = [{ secret_id = "<uuid>", environment = "DB_PASSWORD" }]`
- **THEN** the definition mounts it as `DB_PASSWORD` with version `latest`

#### Scenario: Secret as file
- **WHEN** `file = "/secrets/db"`
- **THEN** the definition mounts it at that path

#### Scenario: Neither or both targets
- **WHEN** a reference sets both or neither of `file` and `environment`, or a relative `file`
- **THEN** the plan is rejected

### Requirement: Image pinning guidance
The README SHALL recommend `image_uri` (and container `image`) pinned by digest (`name@sha256:...`); the module SHALL accept both forms and the examples and the integration fixture SHALL use digests.

#### Scenario: Digest in examples
- **WHEN** the examples and the fixture are read
- **THEN** every image reference carries a `@sha256:` digest

### Requirement: Job triggers
Each entry of `job_triggers` SHALL create a `scaleway_job_trigger` for an existing job with a five-field `schedule`, a non-empty `timezone` and optional `startup_command`/`args`.

#### Scenario: Trigger created
- **WHEN** `job_triggers = { nightly = { job = "etl", schedule = "0 2 * * *", timezone = "Europe/Paris" } }`
- **THEN** one trigger named `nightly` is planned for the job and listed in `job_triggers`

#### Scenario: Unknown job
- **WHEN** `job = "ghost"` is not a key of `jobs`
- **THEN** the plan is rejected naming it

#### Scenario: Invalid schedule
- **WHEN** `schedule = "daily"`
- **THEN** the plan is rejected because a cron needs five fields
