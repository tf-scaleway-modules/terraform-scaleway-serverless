# ==============================================================================
# Common
# ==============================================================================

variable "name" {
  description = "Name of the Containers and Functions namespaces the module creates (each only when its product has resources). Lowercase letters, digits and hyphens, starting with a letter, 1 to 63 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,62}$", var.name))
    error_message = "Name must start with a lowercase letter, contain only lowercase letters, digits and hyphens, and be 1-63 characters."
  }
}

variable "project_id" {
  description = "Scaleway Project ID (UUID) in which everything is created. `null` uses the default project of the provider configuration; the project actually used is exposed by the `project_id` output."
  type        = string
  default     = null

  validation {
    condition     = var.project_id == null || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.project_id))
    error_message = "Project ID must be a valid UUID format."
  }
}

variable "region" {
  description = "Region of every resource: `fr-par`, `nl-ams` or `pl-waw`, the regions where Serverless Containers, Functions and Jobs are all offered (`it-mil` has Containers only and is not accepted). `null` uses the default region of the provider configuration."
  type        = string
  default     = null

  validation {
    condition     = var.region == null || contains(["fr-par", "nl-ams", "pl-waw"], var.region)
    error_message = "Region must be fr-par, nl-ams or pl-waw (where Containers, Functions and Jobs are all offered)."
  }
}

variable "tags" {
  description = "Tags of the namespaces, as `key=value` strings."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for t in var.tags : can(regex("^[^=\\s]+=.+$", t))])
    error_message = "Every tag must be a key=value string, for example env=prod."
  }
}

# ==============================================================================
# Serverless Containers
# ==============================================================================

variable "containers" {
  description = <<-EOT
    Serverless Containers, keyed by container name. Created in a namespace named `name`, which exists only when this map is not empty.
    `image` is required; pin it by digest (`name@sha256:...`). `privacy` is `private` (IAM token required) or `public`.
    A container is reachable only through `public_endpoint = true` (internet, still token-protected when private) and/or `private_network_id` (regional ID `fr-par/<uuid>`, private endpoint); one of them is required.
    `memory_limit_mb` and `cpu_limit` (mvCPU) must be a valid Scaleway pair. `liveness_probe` and `startup_probe` take exactly one of `tcp = true` or `http_path`, plus `failure_threshold` (3), `interval` (`10s`) and `timeout` (`5s`). `scaling_option` takes at most one threshold. `domains` binds custom hostnames (CNAME to the endpoint is yours).
    `null` means the provider default. See the README for every attribute.
  EOT
  type = map(object({
    image                  = string
    description            = optional(string)
    tags                   = optional(list(string), [])
    port                   = optional(number)
    cpu_limit              = optional(number)
    memory_limit_mb        = optional(number)
    min_scale              = optional(number)
    max_scale              = optional(number)
    timeout                = optional(number)
    privacy                = optional(string, "private")
    protocol               = optional(string, "http1")
    https_connections_only = optional(bool, true)
    sandbox                = optional(string, "v2")
    private_network_id     = optional(string)
    # DEVIATION(terraform-variables): `public_endpoint` is not prefixed enable_/is_ so it keeps the
    # family name of scaleway-rdb (cross-module convention C2).
    public_endpoint       = optional(bool, false)
    command               = optional(list(string), [])
    args                  = optional(list(string), [])
    environment_variables = optional(map(string), {})
    registry_sha256       = optional(string)
    liveness_probe = optional(object({
      tcp               = optional(bool, false)
      http_path         = optional(string)
      failure_threshold = optional(number, 3)
      interval          = optional(string, "10s")
      timeout           = optional(string, "5s")
    }))
    startup_probe = optional(object({
      tcp               = optional(bool, false)
      http_path         = optional(string)
      failure_threshold = optional(number, 3)
      interval          = optional(string, "10s")
      timeout           = optional(string, "5s")
    }))
    scaling_option = optional(object({
      concurrent_requests_threshold = optional(number)
      cpu_usage_threshold           = optional(number)
      memory_usage_threshold        = optional(number)
    }))
    domains = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.containers) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Container keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : contains(["public", "private"], c.privacy)])
    error_message = "Container privacy must be public or private."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : contains(["v1", "v2"], c.sandbox)])
    error_message = "Container sandbox must be v1 or v2."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : contains(["http1", "h2c"], c.protocol)])
    error_message = "Container protocol must be http1 or h2c."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : c.min_scale == null || c.max_scale == null || c.min_scale <= c.max_scale])
    error_message = "Container min_scale must not be greater than max_scale."
  }

  validation {
    condition = alltrue([for c in values(var.containers) : alltrue([
      for n in [c.cpu_limit, c.memory_limit_mb, c.timeout] : n == null || n > 0
    ])])
    error_message = "Container cpu_limit, memory_limit_mb and timeout must be positive."
  }

  validation {
    condition = alltrue([for c in values(var.containers) :
      c.scaling_option == null || length([for t in values(c.scaling_option) : t if t != null]) <= 1
    ])
    error_message = "Container scaling_option takes at most one threshold."
  }

  validation {
    condition = alltrue([for c in values(var.containers) : alltrue([
      for p in [c.liveness_probe, c.startup_probe] :
      p == null || (p.tcp ? 1 : 0) + (p.http_path != null ? 1 : 0) == 1
    ])])
    error_message = "A container probe needs exactly one of tcp = true or http_path."
  }

  validation {
    condition = alltrue([for c in values(var.containers) :
      c.private_network_id == null || can(regex("^[a-z]{2}-[a-z]{3}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", c.private_network_id))
    ])
    error_message = "Container private_network_id must be a regional ID such as fr-par/<uuid>, as returned by scaleway_vpc_private_network.id."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : c.public_endpoint || c.private_network_id != null])
    error_message = "A container needs an endpoint: attach a private network (private_network_id) or set public_endpoint = true."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : alltrue([for t in c.tags : can(regex("^[^=\\s]+=.+$", t))])])
    error_message = "Container tags must be key=value strings."
  }

  validation {
    condition     = alltrue([for c in values(var.containers) : alltrue([for h in c.domains : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,}$", h))])])
    error_message = "Container domains must be lowercase DNS hostnames such as app.example.com."
  }
}

variable "container_secret_environment_variables" {
  description = <<-EOT
    Secret environment variables of containers, keyed like `containers`, then by variable name. Sensitive.
    DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/container at v2.93.0), so the values land in the state: encrypt the state backend, supply them through TF_VAR_* or a vault, and prefer reading a secret at runtime from Secret Manager.
  EOT
  type        = map(map(string))
  default     = {}
  sensitive   = true

  validation {
    condition     = alltrue([for k in nonsensitive(keys(var.container_secret_environment_variables)) : contains(keys(var.containers), k)])
    error_message = "Every key of container_secret_environment_variables must be a key of containers."
  }
}

variable "container_triggers" {
  description = <<-EOT
    Container triggers, keyed by trigger name. `container` is a key of `containers`; `destination` is the HTTP call (`http_path` starting with `/`, `http_method` get, post, put, patch or delete). Exactly one source: `cron` (five-field `schedule`, `timezone`, optional `body` and `headers`), `sqs` or `nats`.
    SQS and NATS credentials come from `container_trigger_credentials` under the same key.
  EOT
  type = map(object({
    container   = string
    description = optional(string)
    tags        = optional(list(string), [])
    destination = object({
      http_path   = string
      http_method = string
    })
    cron = optional(object({
      schedule = string
      timezone = string
      body     = optional(string)
      headers  = optional(map(string))
    }))
    sqs = optional(object({
      endpoint   = string
      queue_url  = string
      project_id = optional(string)
      region     = optional(string)
    }))
    nats = optional(object({
      subject     = string
      server_urls = list(string)
      project_id  = optional(string)
      region      = optional(string)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.container_triggers) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Trigger keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for t in values(var.container_triggers) : contains(keys(var.containers), t.container)])
    error_message = "Every container trigger must name an existing key of containers."
  }

  validation {
    condition     = alltrue([for t in values(var.container_triggers) : length([for s in [t.cron, t.sqs, t.nats] : s if s != null]) == 1])
    error_message = "A container trigger needs exactly one source: cron, sqs or nats."
  }

  validation {
    condition = alltrue([for t in values(var.container_triggers) :
      startswith(t.destination.http_path, "/") && contains(["get", "post", "put", "patch", "delete"], t.destination.http_method)
    ])
    error_message = "A trigger destination needs an http_path starting with / and an http_method among get, post, put, patch, delete."
  }

  validation {
    condition     = alltrue([for t in values(var.container_triggers) : t.cron == null || can(regex("^\\S+( \\S+){4}$", t.cron.schedule))])
    error_message = "A cron schedule needs five space-separated fields, for example 0 4 * * *."
  }

  validation {
    condition     = alltrue([for t in values(var.container_triggers) : t.cron == null || t.cron.timezone != ""])
    error_message = "A cron trigger needs a timezone such as Europe/Paris."
  }

  validation {
    condition     = alltrue([for t in values(var.container_triggers) : alltrue([for tag in t.tags : can(regex("^[^=\\s]+=.+$", tag))])])
    error_message = "Trigger tags must be key=value strings."
  }
}

variable "container_trigger_credentials" {
  description = <<-EOT
    Credentials of the SQS and NATS container triggers, keyed like `container_triggers`: `sqs_access_key` and `sqs_secret_key` for an `sqs` trigger, `nats_credentials` (content of the credentials file) for a `nats` trigger. Sensitive.
    DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/container at v2.93.0), so they land in the state; use a dedicated least-privilege Messaging and Queuing credential per trigger and rotate it.
  EOT
  type = map(object({
    sqs_access_key   = optional(string)
    sqs_secret_key   = optional(string)
    nats_credentials = optional(string)
  }))
  default   = {}
  sensitive = true

  validation {
    condition     = alltrue([for k in nonsensitive(keys(var.container_trigger_credentials)) : contains(keys(var.container_triggers), k)])
    error_message = "Every key of container_trigger_credentials must be a key of container_triggers."
  }
}

# ==============================================================================
# Serverless Functions
# ==============================================================================

variable "functions" {
  description = <<-EOT
    Serverless Functions, keyed by function name, deployed from a zip. Created in a namespace named `name`, which exists only when this map is not empty.
    `runtime` (for example `python313`, see `scw function runtime list`), `handler` and `zip_file` are required; `zip_hash` defaults to the SHA-256 of `zip_file`, so a new zip redeploys. `privacy` is `private` (IAM token required) or `public`; `http_option` is `redirected` (HTTP to HTTPS) or `enabled`. `private_network_id` is a regional ID `fr-par/<uuid>`. `memory_limit_mb` is in MB, `timeout` in seconds. `domains` binds custom hostnames.
    `null` means the provider default.
  EOT
  type = map(object({
    runtime               = string
    handler               = string
    zip_file              = string
    zip_hash              = optional(string)
    description           = optional(string)
    tags                  = optional(list(string), [])
    privacy               = optional(string, "private")
    min_scale             = optional(number)
    max_scale             = optional(number)
    memory_limit_mb       = optional(number)
    timeout               = optional(number)
    http_option           = optional(string, "redirected")
    sandbox               = optional(string, "v2")
    private_network_id    = optional(string)
    environment_variables = optional(map(string), {})
    domains               = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.functions) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Function keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : f.runtime != "" && f.handler != "" && f.zip_file != ""])
    error_message = "A function needs a non-empty runtime, handler and zip_file."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : contains(["public", "private"], f.privacy)])
    error_message = "Function privacy must be public or private."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : contains(["v1", "v2"], f.sandbox)])
    error_message = "Function sandbox must be v1 or v2."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : contains(["enabled", "redirected"], f.http_option)])
    error_message = "Function http_option must be enabled or redirected."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : f.min_scale == null || f.max_scale == null || f.min_scale <= f.max_scale])
    error_message = "Function min_scale must not be greater than max_scale."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : alltrue([for n in [f.memory_limit_mb, f.timeout] : n == null || n > 0])])
    error_message = "Function memory_limit_mb and timeout must be positive."
  }

  validation {
    condition = alltrue([for f in values(var.functions) :
      f.private_network_id == null || can(regex("^[a-z]{2}-[a-z]{3}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", f.private_network_id))
    ])
    error_message = "Function private_network_id must be a regional ID such as fr-par/<uuid>, as returned by scaleway_vpc_private_network.id."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : alltrue([for t in f.tags : can(regex("^[^=\\s]+=.+$", t))])])
    error_message = "Function tags must be key=value strings."
  }

  validation {
    condition     = alltrue([for f in values(var.functions) : alltrue([for h in f.domains : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,}$", h))])])
    error_message = "Function domains must be lowercase DNS hostnames such as fn.example.com."
  }
}

variable "function_secret_environment_variables" {
  description = <<-EOT
    Secret environment variables of functions, keyed like `functions`, then by variable name. Sensitive.
    DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/function at v2.93.0), so the values land in the state: encrypt the state backend and supply them through TF_VAR_* or a vault.
  EOT
  type        = map(map(string))
  default     = {}
  sensitive   = true

  validation {
    condition     = alltrue([for k in nonsensitive(keys(var.function_secret_environment_variables)) : contains(keys(var.functions), k)])
    error_message = "Every key of function_secret_environment_variables must be a key of functions."
  }
}

variable "function_crons" {
  description = "Cron triggers of functions, keyed by cron name. `function` is a key of `functions`, `schedule` has five fields, `args` is a JSON string passed to the function (default `{}`)."
  type = map(object({
    function = string
    schedule = string
    args     = optional(string, "{}")
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.function_crons) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Cron keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for c in values(var.function_crons) : contains(keys(var.functions), c.function)])
    error_message = "Every function cron must name an existing key of functions."
  }

  validation {
    condition     = alltrue([for c in values(var.function_crons) : can(regex("^\\S+( \\S+){4}$", c.schedule))])
    error_message = "A cron schedule needs five space-separated fields, for example 0 2 * * *."
  }

  validation {
    condition     = alltrue([for c in values(var.function_crons) : can(jsondecode(c.args))])
    error_message = "Function cron args must be valid JSON."
  }
}

variable "function_triggers" {
  description = "Messaging triggers of functions, keyed by trigger name. `function` is a key of `functions`. Exactly one source: `sqs` (`queue`) or `nats` (`account_id`, `subject`); both take an optional `project_id` and `region`. Neither carries a credential."
  type = map(object({
    function    = string
    description = optional(string)
    sqs = optional(object({
      queue      = string
      project_id = optional(string)
      region     = optional(string)
    }))
    nats = optional(object({
      account_id = string
      subject    = string
      project_id = optional(string)
      region     = optional(string)
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.function_triggers) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Trigger keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for t in values(var.function_triggers) : contains(keys(var.functions), t.function)])
    error_message = "Every function trigger must name an existing key of functions."
  }

  validation {
    condition     = alltrue([for t in values(var.function_triggers) : length([for s in [t.sqs, t.nats] : s if s != null]) == 1])
    error_message = "A function trigger needs exactly one source: sqs or nats."
  }
}

# ==============================================================================
# Serverless Jobs
# ==============================================================================

variable "jobs" {
  description = <<-EOT
    Serverless Job definitions, keyed by job name; no namespace is needed. `image_uri` is required; pin it by digest (`name@sha256:...`).
    `cpu_limit` (mvCPU), `memory_limit_mb` and `local_storage_capacity` (MiB) must be a valid Scaleway combination. `timeout` is a Go duration (`2h30m`). `cron` runs the job on one schedule; use `job_triggers` for more.
    `secret_references` mounts Secret Manager secrets (`secret_id` as UUID or `<region>/<uuid>`, `secret_version`, and exactly one of an absolute `file` or an `environment` variable name): the value never reaches the state. `environment_variables` are plain text, never put a secret there.
  EOT
  type = map(object({
    image_uri              = string
    description            = optional(string)
    cpu_limit              = optional(number, 140)
    memory_limit_mb        = optional(number, 256)
    local_storage_capacity = optional(number, 5120)
    startup_command        = optional(list(string), [])
    args                   = optional(list(string), [])
    timeout                = optional(string)
    environment_variables  = optional(map(string), {})
    cron = optional(object({
      schedule = string
      timezone = string
    }))
    secret_references = optional(list(object({
      secret_id      = string
      secret_version = optional(string, "latest")
      file           = optional(string)
      environment    = optional(string)
    })), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.jobs) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Job keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for j in values(var.jobs) : j.cpu_limit > 0 && j.memory_limit_mb > 0 && j.local_storage_capacity > 0])
    error_message = "Job cpu_limit, memory_limit_mb and local_storage_capacity must be positive."
  }

  validation {
    condition     = alltrue([for j in values(var.jobs) : j.timeout == null || can(regex("^([0-9]+(\\.[0-9]+)?(ns|us|ms|s|m|h))+$", j.timeout))])
    error_message = "Job timeout must be a Go duration such as 30m or 2h30m25s."
  }

  validation {
    condition = alltrue([for j in values(var.jobs) :
      j.cron == null || (can(regex("^\\S+( \\S+){4}$", j.cron.schedule)) && j.cron.timezone != "")
    ])
    error_message = "A job cron needs a five-field schedule such as 0 2 * * * and a non-empty timezone."
  }

  validation {
    condition = alltrue([for j in values(var.jobs) : alltrue([for r in j.secret_references :
      can(regex("^([a-z]{2}-[a-z]{3}/)?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", r.secret_id))
    ])])
    error_message = "A secret reference secret_id must be a UUID or <region>/<uuid>."
  }

  validation {
    condition = alltrue([for j in values(var.jobs) : alltrue([for r in j.secret_references :
      (r.file != null) != (r.environment != null) && (r.file == null || startswith(r.file, "/"))
    ])])
    error_message = "A secret reference needs exactly one of an absolute file path or an environment variable name."
  }
}

variable "job_triggers" {
  description = "Cron triggers of job definitions, keyed by trigger name. `job` is a key of `jobs`, `schedule` has five fields, `timezone` is a tz database name; `startup_command` and `args` override the job's for this trigger."
  type = map(object({
    job             = string
    schedule        = string
    timezone        = string
    startup_command = optional(list(string), [])
    args            = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.job_triggers) : can(regex("^[a-z][a-z0-9-]{0,62}$", k))])
    error_message = "Trigger keys must start with a lowercase letter and contain only lowercase letters, digits and hyphens (1-63 characters)."
  }

  validation {
    condition     = alltrue([for t in values(var.job_triggers) : contains(keys(var.jobs), t.job)])
    error_message = "Every job trigger must name an existing key of jobs."
  }

  validation {
    condition     = alltrue([for t in values(var.job_triggers) : can(regex("^\\S+( \\S+){4}$", t.schedule)) && t.timezone != ""])
    error_message = "A job trigger needs a five-field schedule such as 0 2 * * * and a non-empty timezone."
  }
}
