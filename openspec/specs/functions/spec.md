# functions Specification

## Purpose
Create Serverless Functions deployed from a zip, with their custom domains, crons and SQS/NATS triggers, private by default.

## Requirements

### Requirement: Function namespace
The module SHALL create one `scaleway_function_namespace` named `name` only when `functions` is not empty, and SHALL create all functions in it.

#### Scenario: Functions requested
- **WHEN** `functions` has one entry
- **THEN** one namespace and one function are planned and `function_namespace_id` is set

#### Scenario: No functions
- **WHEN** `functions = {}`
- **THEN** no namespace is planned and `function_namespace_id` is `null`

### Requirement: Function resource
For each entry of `functions` the module SHALL create a `scaleway_function` named after the map key from `runtime`, `handler` and `zip_file`, always deployed (`deploy = true`), with `zip_hash` defaulting to the SHA-256 of the file and unset optional arguments sent as `null`.

#### Scenario: Minimal function
- **WHEN** a function sets `runtime`, `handler` and `zip_file`
- **THEN** it is planned with `privacy = "private"`, `http_option = "redirected"`, `sandbox = "v2"`, `deploy = true` and `zip_hash = filesha256(zip_file)`

#### Scenario: Explicit hash
- **WHEN** `zip_hash` is set
- **THEN** that value is sent instead of the file hash

#### Scenario: Missing required attribute
- **WHEN** `runtime`, `handler` or `zip_file` is omitted or empty
- **THEN** the configuration or plan is rejected

### Requirement: Function private network and tags
`private_network_id`, when set, SHALL be a regional ID `<region>/<uuid>` and `tags` of a function SHALL be `key=value` strings.

#### Scenario: Bare UUID network
- **WHEN** `private_network_id` is a bare UUID
- **THEN** the plan is rejected naming the regional form

#### Scenario: Malformed tag
- **WHEN** `tags = ["production"]`
- **THEN** the plan is rejected naming the `key=value` form

### Requirement: Function input validation
The module SHALL reject `privacy` other than `public`/`private`, `sandbox` other than `v1`/`v2`, `http_option` other than `enabled`/`redirected`, `min_scale > max_scale` and non-positive `memory_limit_mb`/`timeout`.

#### Scenario: Invalid privacy
- **WHEN** `privacy = "internal"`
- **THEN** the plan is rejected naming `public` and `private`

#### Scenario: Invalid sandbox
- **WHEN** `sandbox = "v3"`
- **THEN** the plan is rejected naming `v1` and `v2`

#### Scenario: Invalid HTTP option
- **WHEN** `http_option = "both"`
- **THEN** the plan is rejected naming `enabled` and `redirected`

#### Scenario: Inverted scale
- **WHEN** `min_scale = 5` and `max_scale = 2`
- **THEN** the plan is rejected

#### Scenario: Non-positive size
- **WHEN** `memory_limit_mb = 0`
- **THEN** the plan is rejected

### Requirement: Function secret environment variables
Secret values SHALL be given in `function_secret_environment_variables`, keyed by function, `sensitive`, and sent as `secret_environment_variables`; unknown keys SHALL be rejected.

#### Scenario: Secret passed
- **WHEN** `function_secret_environment_variables = { api = { TOKEN = "s" } }`
- **THEN** the function `api` receives it and the plan redacts the value

#### Scenario: Unknown function key
- **WHEN** the key is not in `functions`
- **THEN** the plan is rejected naming the key

### Requirement: Function custom domains
Each entry of `domains` SHALL create a `scaleway_function_domain` addressed `"<function>/<hostname>"`; each hostname SHALL be a valid DNS name.

#### Scenario: Domain bound
- **WHEN** `domains = ["fn.example.com"]`
- **THEN** one `scaleway_function_domain` is planned and listed in `function_domains`

#### Scenario: Invalid hostname
- **WHEN** `domains = ["not a host"]`
- **THEN** the plan is rejected

### Requirement: Function crons
Each entry of `function_crons` SHALL create a `scaleway_function_cron` for an existing function with a five-field `schedule` and `args` as a JSON string defaulting to `{}`.

#### Scenario: Cron created
- **WHEN** `function_crons = { nightly = { function = "api", schedule = "0 2 * * *" } }`
- **THEN** one cron is planned with `args = "{}"`

#### Scenario: Invalid schedule
- **WHEN** `schedule = "daily"`
- **THEN** the plan is rejected because a cron needs five fields

#### Scenario: Invalid args
- **WHEN** `args = "not json"`
- **THEN** the plan is rejected

#### Scenario: Unknown function
- **WHEN** `function = "ghost"` is not a key of `functions`
- **THEN** the plan is rejected naming it

### Requirement: Function triggers
Each entry of `function_triggers` SHALL create a `scaleway_function_trigger` for an existing function with exactly one source, `sqs` (`queue`) or `nats` (`account_id`, `subject`); no credential is needed.

#### Scenario: SQS trigger
- **WHEN** a trigger sets `sqs = { queue = "jobs" }`
- **THEN** one trigger is planned and listed in `function_triggers`

#### Scenario: NATS trigger
- **WHEN** a trigger sets `nats = { account_id = "...", subject = "events" }`
- **THEN** one trigger is planned

#### Scenario: No source or two sources
- **WHEN** a trigger sets none of, or both of, `sqs` and `nats`
- **THEN** the plan is rejected

#### Scenario: Unknown function
- **WHEN** `function = "ghost"` is not a key of `functions`
- **THEN** the plan is rejected naming it
