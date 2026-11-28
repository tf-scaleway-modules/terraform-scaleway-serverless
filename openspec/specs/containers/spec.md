# containers Specification

## Purpose
Create Serverless Containers and what belongs to them (namespace, custom domains, cron/SQS/NATS triggers) with private-by-default settings.

## Requirements

### Requirement: Container namespace
The module SHALL create one `scaleway_container_namespace` named `name` with `tags` and `project_id`/`region` only when `containers` is not empty, and SHALL create all containers in it.

#### Scenario: Containers requested
- **WHEN** `containers` has one entry
- **THEN** one namespace and one container are planned and `container_namespace_id` is set

#### Scenario: No containers
- **WHEN** `containers = {}`
- **THEN** no namespace is planned and `container_namespace_id` is `null`

### Requirement: Container resource
For each entry of `containers` the module SHALL create a `scaleway_container` named after the map key, from `image`, with `memory_limit_mb` converted to `memory_limit_bytes`, and unset optional arguments sent as `null`.

#### Scenario: Minimal container
- **WHEN** `containers = { app = { image = "nginx:latest", public_endpoint = true } }`
- **THEN** a container `app` is planned with `privacy = "private"`, `protocol = "http1"`, `https_connections_only = true`, `sandbox = "v2"` and no explicit scale, CPU or memory

#### Scenario: Memory conversion
- **WHEN** `memory_limit_mb = 256`
- **THEN** `memory_limit_bytes = 256000000` is sent

### Requirement: Container tags
`tags` of a container, a container trigger and (through `var.tags`) the namespace SHALL be `key=value` strings.

#### Scenario: Malformed tag
- **WHEN** `tags = ["production"]` or `tags = ["=x"]`
- **THEN** the plan is rejected naming the `key=value` form

### Requirement: Container input validation
The module SHALL reject `privacy` other than `public`/`private`, `sandbox` other than `v1`/`v2`, `protocol` other than `http1`/`h2c`, `min_scale > max_scale`, non-positive `cpu_limit`/`memory_limit_mb`/`timeout`, more than one `scaling_option` threshold, and a probe without exactly one of `tcp = true` or `http_path`.

#### Scenario: Invalid privacy
- **WHEN** `privacy = "internal"`
- **THEN** the plan is rejected naming `public` and `private`

#### Scenario: Invalid sandbox
- **WHEN** `sandbox = "v3"`
- **THEN** the plan is rejected naming `v1` and `v2`

#### Scenario: Invalid protocol
- **WHEN** `protocol = "grpc"`
- **THEN** the plan is rejected naming `http1` and `h2c`

#### Scenario: Inverted scale
- **WHEN** `min_scale = 5` and `max_scale = 2`
- **THEN** the plan is rejected

#### Scenario: Non-positive size
- **WHEN** `memory_limit_mb = 0`
- **THEN** the plan is rejected

#### Scenario: Two scaling thresholds
- **WHEN** `scaling_option` sets `cpu_usage_threshold` and `memory_usage_threshold`
- **THEN** the plan is rejected because at most one is allowed

#### Scenario: Ambiguous probe
- **WHEN** `liveness_probe = { tcp = true, http_path = "/ping" }` or neither is set
- **THEN** the plan is rejected

### Requirement: Private networking and endpoints
A container SHALL have no internet endpoint unless `public_endpoint = true` (default `false`, sent as `enable_default_public_endpoint`); `private_network_id`, when set, SHALL be a regional ID `<region>/<uuid>` and enables the private endpoint. A container with neither SHALL be rejected.

#### Scenario: Neither endpoint
- **WHEN** `public_endpoint = false` and `private_network_id = null`
- **THEN** the plan is rejected with "attach a private network or set public_endpoint = true"

#### Scenario: Private-only container
- **WHEN** `private_network_id = "fr-par/<uuid>"` and `public_endpoint` is left at `false`
- **THEN** the container is planned with the default public endpoint disabled, the private endpoint enabled, and `private_endpoint` exposed in `containers`

#### Scenario: Public endpoint opt-in
- **WHEN** `public_endpoint = true` with `privacy = "private"`
- **THEN** the endpoint exists and still requires an IAM token

#### Scenario: Bare UUID network
- **WHEN** `private_network_id` is a bare UUID or `fr-par/not-a-uuid`
- **THEN** the plan is rejected naming the regional form

### Requirement: Container secret environment variables
Secret values SHALL be given in `container_secret_environment_variables`, keyed by container, `sensitive`, and sent as `secret_environment_variables`; unknown keys SHALL be rejected.

#### Scenario: Secret passed
- **WHEN** `container_secret_environment_variables = { app = { API_KEY = "s" } }`
- **THEN** the container `app` receives it and the plan redacts the value

#### Scenario: Unknown container key
- **WHEN** the key `other` is not in `containers`
- **THEN** the plan is rejected naming the key

### Requirement: Container custom domains
Each entry of `domains` SHALL create a `scaleway_container_domain` for that container, addressed `"<container>/<hostname>"`; each hostname SHALL be a valid DNS name.

#### Scenario: Domain bound
- **WHEN** `domains = ["app.example.com"]`
- **THEN** one `scaleway_container_domain` is planned and listed in `container_domains`

#### Scenario: Invalid hostname
- **WHEN** `domains = ["not a host"]`
- **THEN** the plan is rejected

### Requirement: Container triggers
Each entry of `container_triggers` SHALL create a `scaleway_container_trigger` for an existing container with `destination` (`http_path` starting with `/`, `http_method` among `get`, `post`, `put`, `patch`, `delete`) and exactly one source: `cron`, `sqs` or `nats`. SQS/NATS credentials SHALL come from `container_trigger_credentials` under the same key and be required for those sources.

#### Scenario: Cron trigger
- **WHEN** a trigger sets `cron = { schedule = "0 4 * * *", timezone = "Europe/Paris" }`
- **THEN** a trigger is planned with no credential needed

#### Scenario: No source or two sources
- **WHEN** a trigger sets none of, or more than one of, `cron`, `sqs`, `nats`
- **THEN** the plan is rejected

#### Scenario: Unknown container
- **WHEN** `container = "ghost"` is not a key of `containers`
- **THEN** the plan is rejected naming it

#### Scenario: Invalid method or path
- **WHEN** `http_method = "trace"` or `http_path = "ping"`
- **THEN** the plan is rejected

#### Scenario: Cron format
- **WHEN** `schedule = "* * *"`
- **THEN** the plan is rejected because a cron needs five fields

#### Scenario: SQS without credentials
- **WHEN** an `sqs` trigger has no `sqs_access_key` and `sqs_secret_key` in `container_trigger_credentials`
- **THEN** the plan fails the precondition of the trigger naming the key

#### Scenario: NATS without credentials
- **WHEN** a `nats` trigger has no `nats_credentials`
- **THEN** the plan fails the precondition of the trigger naming the key

#### Scenario: Credentials for an unknown trigger
- **WHEN** `container_trigger_credentials` has a key absent from `container_triggers`
- **THEN** the plan is rejected naming the key
