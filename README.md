<p align="center">
  <img src="https://raw.githubusercontent.com/tf-scaleway-modules/.github/main/profile/assets/modules/tf-scaleway-serverless-logo.png" alt="TF Scaleway Serverless" width="600">
</p>

# Scaleway Serverless Terraform Module

[![License: Apache 2.0][apache-shield]][apache]
[![OpenTofu | Terraform >= 1.11][terraform-badge]][terraform-url]
[![Scaleway provider ~> 2.93][scaleway-badge]][scaleway-url]
[![Latest release][release-badge]][release-url]
[![Pipeline status][pipeline-badge]][pipeline-url]
[![GitHub mirror][github-badge]][github-url]

OpenTofu/Terraform module for **Scaleway Serverless**: Containers, Functions and Jobs in one small module. Every group is a map that defaults to empty, so you create only what you ask for. Defaults are private: authenticated endpoints, HTTPS only, sandbox v2, no internet endpoint unless you opt in.

## Features

- **Containers**: namespace (created only when needed), containers, custom domains, cron/SQS/NATS triggers.
- **Functions**: namespace (created only when needed), functions deployed from a zip, custom domains, crons, SQS/NATS triggers.
- **Jobs**: job definitions with an inline cron, Secret Manager references (the value never reaches the state) and job triggers.
- **Secure by default**: `privacy = "private"`, HTTPS only, sandbox `v2`, `public_endpoint = false`; public exposure raises a plan-time warning.
- **No deprecated provider surface**: no container/function tokens, `container_cron`, `registry_image`, `health_check`, or job `command`.

## Quick Start

Requirements: OpenTofu or Terraform `>= 1.11.0`, provider `scaleway/scaleway ~> 2.93` (the floor is set by `scaleway_job_trigger`, new in 2.93.0), Scaleway credentials in the provider configuration of the caller (the module never configures a provider).

```hcl
module "serverless" {
  source = "git::https://gitlab.com/leminnov/terraform/modules/scaleway-serverless.git?ref=v1.0.0"

  name = "my-app"

  containers = {
    app = {
      image           = "docker.io/nginxinc/nginx-unprivileged@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6"
      port            = 8080
      public_endpoint = true # reachable from the internet, still needs an IAM token (privacy = "private")
    }
  }

  functions = {
    api = {
      runtime  = "python313"
      handler  = "handler.handle"
      zip_file = "function.zip"
    }
  }

  jobs = {
    etl = {
      image_uri = "docker.io/library/alpine@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf"
      cron      = { schedule = "0 2 * * *", timezone = "Europe/Paris" }
      secret_references = [
        { secret_id = "11111111-1111-1111-1111-111111111111", environment = "DB_PASSWORD" },
      ]
    }
  }
}
```

Pin every `image` and `image_uri` by digest (`name@sha256:...`): a tag can change under you. See `examples/minimal` and `examples/complete`.

### Calling a private container or function

`privacy = "private"` requires an IAM token: create an IAM application with the `ContainersPrivateAccess` / `FunctionsPrivateAccess` permission sets and call the endpoint with `X-Auth-Token: <secret key>`. The module creates no IAM objects.

### Private network

A container or function takes `private_network_id` as a regional ID (`fr-par/<uuid>`, what `scaleway_vpc_private_network.id` returns); a bare UUID is rejected because it would not match what the provider reads back. A container on a private network gets a private endpoint; without `public_endpoint = true` it has no internet endpoint, and a container with neither is rejected.

## Secure defaults and what lands in state

| Item | State | Why |
|------|-------|-----|
| `container_secret_environment_variables`, `function_secret_environment_variables` | Yes (sensitive) | The provider has no write-only argument for them: nothing named `WriteOnly` in `internal/services/container`, `function` or `jobs` at provider v2.93.0 |
| `container_trigger_credentials` | Yes (sensitive) | Same |
| Job `secret_references` | IDs only | The value stays in Secret Manager |
| `environment_variables` | Yes (plain text) | Never put a secret there; the `secret_like_environment_variables` check warns |

These are `DEVIATION(terraform-security)`, documented in [SECURITY.md](SECURITY.md). Encrypt and restrict the state backend, and prefer Secret Manager for jobs.

## Known limitations (v1.0.0)

- SQS/NATS container triggers and real custom domains are covered by unit tests only: they need Messaging and Queuing credentials and an owned DNS zone (see [TESTING.md](TESTING.md)).
- One namespace per product, named `name`; an existing namespace cannot be reused.
- `memory_limit_mb` and `cpu_limit` must be a valid Scaleway pair (see the Scaleway documentation); the API validates it.

## Testing and compatibility

[TESTING.md](TESTING.md) describes the unit suite (`tofu test`, mock provider) and the integration suite (`mise run test-integration`, a real Scaleway project). What was applied for the latest release:

| Check | Provider | OpenTofu | Terraform | Applied or validated | Date | Result |
|-------|----------|----------|-----------|----------------------|------|--------|
| `tests/integration` (owner) | 2.93.0 | 1.13.10 | n/a | applied, empty second plan, destroyed | 2026-11-28 | pass |
| `examples/minimal` | 2.93.0 | 1.13.10 | 1.17.2 | validated | 2026-11-28 | pass |
| `examples/complete` | 2.93.0 | 1.13.10 | 1.17.2 (validated) | applied, empty second plan, destroyed (OpenTofu) | 2026-11-28 | pass |

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_scaleway"></a> [scaleway](#requirement\_scaleway) | ~> 2.93 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_scaleway"></a> [scaleway](#provider\_scaleway) | ~> 2.93 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [scaleway_container.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/container) | resource |
| [scaleway_container_domain.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/container_domain) | resource |
| [scaleway_container_namespace.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/container_namespace) | resource |
| [scaleway_container_trigger.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/container_trigger) | resource |
| [scaleway_function.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/function) | resource |
| [scaleway_function_cron.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/function_cron) | resource |
| [scaleway_function_domain.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/function_domain) | resource |
| [scaleway_function_namespace.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/function_namespace) | resource |
| [scaleway_function_trigger.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/function_trigger) | resource |
| [scaleway_job_definition.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/job_definition) | resource |
| [scaleway_job_trigger.this](https://registry.terraform.io/providers/scaleway/scaleway/latest/docs/resources/job_trigger) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_container_secret_environment_variables"></a> [container\_secret\_environment\_variables](#input\_container\_secret\_environment\_variables) | Secret environment variables of containers, keyed like `containers`, then by variable name. Sensitive.<br/>DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/container at v2.93.0), so the values land in the state: encrypt the state backend, supply them through TF\_VAR\_* or a vault, and prefer reading a secret at runtime from Secret Manager. | `map(map(string))` | `{}` | no |
| <a name="input_container_trigger_credentials"></a> [container\_trigger\_credentials](#input\_container\_trigger\_credentials) | Credentials of the SQS and NATS container triggers, keyed like `container_triggers`: `sqs_access_key` and `sqs_secret_key` for an `sqs` trigger, `nats_credentials` (content of the credentials file) for a `nats` trigger. Sensitive.<br/>DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/container at v2.93.0), so they land in the state; use a dedicated least-privilege Messaging and Queuing credential per trigger and rotate it. | <pre>map(object({<br/>    sqs_access_key   = optional(string)<br/>    sqs_secret_key   = optional(string)<br/>    nats_credentials = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_container_triggers"></a> [container\_triggers](#input\_container\_triggers) | Container triggers, keyed by trigger name. `container` is a key of `containers`; `destination` is the HTTP call (`http_path` starting with `/`, `http_method` get, post, put, patch or delete). Exactly one source: `cron` (five-field `schedule`, `timezone`, optional `body` and `headers`), `sqs` or `nats`.<br/>SQS and NATS credentials come from `container_trigger_credentials` under the same key. | <pre>map(object({<br/>    container   = string<br/>    description = optional(string)<br/>    tags        = optional(list(string), [])<br/>    destination = object({<br/>      http_path   = string<br/>      http_method = string<br/>    })<br/>    cron = optional(object({<br/>      schedule = string<br/>      timezone = string<br/>      body     = optional(string)<br/>      headers  = optional(map(string))<br/>    }))<br/>    sqs = optional(object({<br/>      endpoint   = string<br/>      queue_url  = string<br/>      project_id = optional(string)<br/>      region     = optional(string)<br/>    }))<br/>    nats = optional(object({<br/>      subject     = string<br/>      server_urls = list(string)<br/>      project_id  = optional(string)<br/>      region      = optional(string)<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_containers"></a> [containers](#input\_containers) | Serverless Containers, keyed by container name. Created in a namespace named `name`, which exists only when this map is not empty.<br/>`image` is required; pin it by digest (`name@sha256:...`). `privacy` is `private` (IAM token required) or `public`.<br/>A container is reachable only through `public_endpoint = true` (internet, still token-protected when private) and/or `private_network_id` (regional ID `fr-par/<uuid>`, private endpoint); one of them is required.<br/>`memory_limit_mb` and `cpu_limit` (mvCPU) must be a valid Scaleway pair. `liveness_probe` and `startup_probe` take exactly one of `tcp = true` or `http_path`, plus `failure_threshold` (3), `interval` (`10s`) and `timeout` (`5s`). `scaling_option` takes at most one threshold. `domains` binds custom hostnames (CNAME to the endpoint is yours).<br/>`null` means the provider default. See the README for every attribute. | <pre>map(object({<br/>    image                  = string<br/>    description            = optional(string)<br/>    tags                   = optional(list(string), [])<br/>    port                   = optional(number)<br/>    cpu_limit              = optional(number)<br/>    memory_limit_mb        = optional(number)<br/>    min_scale              = optional(number)<br/>    max_scale              = optional(number)<br/>    timeout                = optional(number)<br/>    privacy                = optional(string, "private")<br/>    protocol               = optional(string, "http1")<br/>    https_connections_only = optional(bool, true)<br/>    sandbox                = optional(string, "v2")<br/>    private_network_id     = optional(string)<br/>    # DEVIATION(terraform-variables): `public_endpoint` is not prefixed enable_/is_ so it keeps the<br/>    # family name of scaleway-rdb (cross-module convention C2).<br/>    public_endpoint       = optional(bool, false)<br/>    command               = optional(list(string), [])<br/>    args                  = optional(list(string), [])<br/>    environment_variables = optional(map(string), {})<br/>    registry_sha256       = optional(string)<br/>    liveness_probe = optional(object({<br/>      tcp               = optional(bool, false)<br/>      http_path         = optional(string)<br/>      failure_threshold = optional(number, 3)<br/>      interval          = optional(string, "10s")<br/>      timeout           = optional(string, "5s")<br/>    }))<br/>    startup_probe = optional(object({<br/>      tcp               = optional(bool, false)<br/>      http_path         = optional(string)<br/>      failure_threshold = optional(number, 3)<br/>      interval          = optional(string, "10s")<br/>      timeout           = optional(string, "5s")<br/>    }))<br/>    scaling_option = optional(object({<br/>      concurrent_requests_threshold = optional(number)<br/>      cpu_usage_threshold           = optional(number)<br/>      memory_usage_threshold        = optional(number)<br/>    }))<br/>    domains = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_function_crons"></a> [function\_crons](#input\_function\_crons) | Cron triggers of functions, keyed by cron name. `function` is a key of `functions`, `schedule` has five fields, `args` is a JSON string passed to the function (default `{}`). | <pre>map(object({<br/>    function = string<br/>    schedule = string<br/>    args     = optional(string, "{}")<br/>  }))</pre> | `{}` | no |
| <a name="input_function_secret_environment_variables"></a> [function\_secret\_environment\_variables](#input\_function\_secret\_environment\_variables) | Secret environment variables of functions, keyed like `functions`, then by variable name. Sensitive.<br/>DEVIATION(terraform-security): the provider has no write-only argument for them (none in internal/services/function at v2.93.0), so the values land in the state: encrypt the state backend and supply them through TF\_VAR\_* or a vault. | `map(map(string))` | `{}` | no |
| <a name="input_function_triggers"></a> [function\_triggers](#input\_function\_triggers) | Messaging triggers of functions, keyed by trigger name. `function` is a key of `functions`. Exactly one source: `sqs` (`queue`) or `nats` (`account_id`, `subject`); both take an optional `project_id` and `region`. Neither carries a credential. | <pre>map(object({<br/>    function    = string<br/>    description = optional(string)<br/>    sqs = optional(object({<br/>      queue      = string<br/>      project_id = optional(string)<br/>      region     = optional(string)<br/>    }))<br/>    nats = optional(object({<br/>      account_id = string<br/>      subject    = string<br/>      project_id = optional(string)<br/>      region     = optional(string)<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_functions"></a> [functions](#input\_functions) | Serverless Functions, keyed by function name, deployed from a zip. Created in a namespace named `name`, which exists only when this map is not empty.<br/>`runtime` (for example `python313`, see `scw function runtime list`), `handler` and `zip_file` are required; `zip_hash` defaults to the SHA-256 of `zip_file`, so a new zip redeploys. `privacy` is `private` (IAM token required) or `public`; `http_option` is `redirected` (HTTP to HTTPS) or `enabled`. `private_network_id` is a regional ID `fr-par/<uuid>`. `memory_limit_mb` is in MB, `timeout` in seconds. `domains` binds custom hostnames.<br/>`null` means the provider default. | <pre>map(object({<br/>    runtime               = string<br/>    handler               = string<br/>    zip_file              = string<br/>    zip_hash              = optional(string)<br/>    description           = optional(string)<br/>    tags                  = optional(list(string), [])<br/>    privacy               = optional(string, "private")<br/>    min_scale             = optional(number)<br/>    max_scale             = optional(number)<br/>    memory_limit_mb       = optional(number)<br/>    timeout               = optional(number)<br/>    http_option           = optional(string, "redirected")<br/>    sandbox               = optional(string, "v2")<br/>    private_network_id    = optional(string)<br/>    environment_variables = optional(map(string), {})<br/>    domains               = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_job_triggers"></a> [job\_triggers](#input\_job\_triggers) | Cron triggers of job definitions, keyed by trigger name. `job` is a key of `jobs`, `schedule` has five fields, `timezone` is a tz database name; `startup_command` and `args` override the job's for this trigger. | <pre>map(object({<br/>    job             = string<br/>    schedule        = string<br/>    timezone        = string<br/>    startup_command = optional(list(string), [])<br/>    args            = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_jobs"></a> [jobs](#input\_jobs) | Serverless Job definitions, keyed by job name; no namespace is needed. `image_uri` is required; pin it by digest (`name@sha256:...`).<br/>`cpu_limit` (mvCPU), `memory_limit_mb` and `local_storage_capacity` (MiB) must be a valid Scaleway combination. `timeout` is a Go duration (`2h30m`). `cron` runs the job on one schedule; use `job_triggers` for more.<br/>`secret_references` mounts Secret Manager secrets (`secret_id` as UUID or `<region>/<uuid>`, `secret_version`, and exactly one of an absolute `file` or an `environment` variable name): the value never reaches the state. `environment_variables` are plain text, never put a secret there. | <pre>map(object({<br/>    image_uri              = string<br/>    description            = optional(string)<br/>    cpu_limit              = optional(number, 140)<br/>    memory_limit_mb        = optional(number, 256)<br/>    local_storage_capacity = optional(number, 5120)<br/>    startup_command        = optional(list(string), [])<br/>    args                   = optional(list(string), [])<br/>    timeout                = optional(string)<br/>    environment_variables  = optional(map(string), {})<br/>    cron = optional(object({<br/>      schedule = string<br/>      timezone = string<br/>    }))<br/>    secret_references = optional(list(object({<br/>      secret_id      = string<br/>      secret_version = optional(string, "latest")<br/>      file           = optional(string)<br/>      environment    = optional(string)<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the Containers and Functions namespaces the module creates (each only when its product has resources). Lowercase letters, digits and hyphens, starting with a letter, 1 to 63 characters. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Scaleway Project ID (UUID) in which everything is created. `null` uses the default project of the provider configuration; the project actually used is exposed by the `project_id` output. | `string` | `null` | no |
| <a name="input_region"></a> [region](#input\_region) | Region of every resource: `fr-par`, `nl-ams` or `pl-waw`, the regions where Serverless Containers, Functions and Jobs are all offered (`it-mil` has Containers only and is not accepted). `null` uses the default region of the provider configuration. | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags of the namespaces, as `key=value` strings. | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_container_domains"></a> [container\_domains](#output\_container\_domains) | Custom domains of containers by `<container>/<hostname>`: id and hostname. |
| <a name="output_container_namespace_id"></a> [container\_namespace\_id](#output\_container\_namespace\_id) | ID of the Containers namespace, or null when no container is requested. |
| <a name="output_container_triggers"></a> [container\_triggers](#output\_container\_triggers) | Container triggers by key: id. |
| <a name="output_containers"></a> [containers](#output\_containers) | Containers by key: id, name, region, status, and the public endpoint (null unless `public_endpoint = true`) and the private endpoint (null without a private network). |
| <a name="output_function_crons"></a> [function\_crons](#output\_function\_crons) | Function crons by key: id. |
| <a name="output_function_domains"></a> [function\_domains](#output\_function\_domains) | Custom domains of functions by `<function>/<hostname>`: id and hostname. |
| <a name="output_function_namespace_id"></a> [function\_namespace\_id](#output\_function\_namespace\_id) | ID of the Functions namespace, or null when no function is requested. |
| <a name="output_function_triggers"></a> [function\_triggers](#output\_function\_triggers) | Function triggers by key: id. |
| <a name="output_functions"></a> [functions](#output\_functions) | Functions by key: id, name, region and the native domain name. |
| <a name="output_job_triggers"></a> [job\_triggers](#output\_job\_triggers) | Job triggers by key: id. |
| <a name="output_jobs"></a> [jobs](#output\_jobs) | Job definitions by key: id, name and region. |
| <a name="output_project_id"></a> [project\_id](#output\_project\_id) | Project in which the resources were created (the project\_id input, or the provider default when null). |
<!-- END_TF_DOCS -->

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE) for details.

Copyright 2026 - This module is independently maintained and not affiliated with Scaleway.

## Disclaimer

This module is provided "as is" without warranty of any kind. Always test in non-production environments first.

[apache-shield]: https://img.shields.io/badge/License-Apache%202.0-blue
[apache]: https://opensource.org/licenses/Apache-2.0
[terraform-badge]: https://img.shields.io/badge/OpenTofu%20%7C%20Terraform-%E2%89%A5%201.11-7B42BC
[terraform-url]: https://opentofu.org
[scaleway-badge]: https://img.shields.io/badge/Scaleway%20provider-~%3E%202.93-4F0599
[scaleway-url]: https://registry.terraform.io/providers/scaleway/scaleway/latest
[release-badge]: https://img.shields.io/gitlab/v/release/leminnov/terraform/modules/scaleway-serverless?sort=semver&logo=gitlab
[release-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-serverless/-/releases
[pipeline-badge]: https://gitlab.com/leminnov/terraform/modules/scaleway-serverless/badges/main/pipeline.svg
[pipeline-url]: https://gitlab.com/leminnov/terraform/modules/scaleway-serverless/-/pipelines?ref=main
[github-badge]: https://img.shields.io/badge/GitHub-mirror-181717?logo=github
[github-url]: https://github.com/tf-scaleway-modules/terraform-scaleway-serverless
