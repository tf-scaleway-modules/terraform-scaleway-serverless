# Unit tests: mock provider, command = plan, no account and no network beyond init.

mock_provider "scaleway" {
  # The provider validates IDs: the mock must return regional UUIDs.
  mock_resource "scaleway_container_namespace" {
    defaults = { id = "fr-par/11111111-1111-1111-1111-111111111111" }
  }

  mock_resource "scaleway_container" {
    defaults = { id = "fr-par/22222222-2222-2222-2222-222222222222" }
  }

  mock_resource "scaleway_function_namespace" {
    defaults = { id = "fr-par/33333333-3333-3333-3333-333333333333" }
  }

  mock_resource "scaleway_function" {
    defaults = { id = "fr-par/44444444-4444-4444-4444-444444444444" }
  }

  mock_resource "scaleway_job_definition" {
    defaults = { id = "fr-par/55555555-5555-5555-5555-555555555555" }
  }
}

variables {
  name = "tfmod"
}

# A zip_file only needs to be an existing file (filesha256); the mock never reads it.

run "only_name_plans_nothing" {
  command = plan

  assert {
    condition     = length(scaleway_container_namespace.this) == 0 && length(scaleway_function_namespace.this) == 0
    error_message = "No namespace without resources."
  }

  assert {
    condition     = length(scaleway_container.this) + length(scaleway_function.this) + length(scaleway_job_definition.this) == 0
    error_message = "No resource by default."
  }

  assert {
    condition     = output.container_namespace_id == null && output.function_namespace_id == null
    error_message = "Namespace IDs must be null."
  }

  assert {
    condition     = length(output.containers) == 0 && length(output.functions) == 0 && length(output.jobs) == 0
    error_message = "Maps must be empty."
  }
}

run "rejects_project_id" {
  command = plan

  expect_failures = [var.project_id]

  variables {
    project_id = "1234"
  }
}

run "rejects_region" {
  command = plan

  expect_failures = [var.region]

  variables {
    region = "Paris"
  }
}

run "rejects_region_without_functions_and_jobs" {
  command = plan

  expect_failures = [var.region]

  variables {
    region = "it-mil"
  }
}

run "rejects_name" {
  command = plan

  expect_failures = [var.name]

  variables {
    name = "1-app"
  }
}

run "rejects_name_uppercase" {
  command = plan

  expect_failures = [var.name]

  variables {
    name = "App"
  }
}

run "rejects_tags" {
  command = plan

  expect_failures = [var.tags]

  variables {
    tags = ["production"]
  }
}

run "rejects_container_key" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { "My_App" = { image = "x", public_endpoint = true } }
  }
}

run "minimal_container" {
  command = plan

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
  }

  assert {
    condition     = length(scaleway_container_namespace.this) == 1 && contains(keys(scaleway_container_namespace.this), "tfmod")
    error_message = "One namespace named after the module name."
  }

  assert {
    condition = (scaleway_container.this["app"].privacy == "private" && scaleway_container.this["app"].protocol == "http1" &&
      scaleway_container.this["app"].https_connections_only && scaleway_container.this["app"].sandbox == "v2" &&
    scaleway_container.this["app"].enable_default_public_endpoint)
    error_message = "Secure container defaults."
  }

  assert {
    condition     = contains(keys(output.containers), "app")
    error_message = "containers output keyed like the input."
  }
}

run "container_memory_conversion" {
  command = plan

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, memory_limit_mb = 256 } }
  }

  assert {
    condition     = scaleway_container.this["app"].memory_limit_bytes == 256000000
    error_message = "MB to bytes."
  }
}

run "container_private_only" {
  command = plan

  variables {
    containers = { app = { image = "x", private_network_id = "fr-par/11111111-1111-1111-1111-111111111111" } }
  }

  assert {
    condition     = !scaleway_container.this["app"].enable_default_public_endpoint && scaleway_container.this["app"].enable_private_endpoint
    error_message = "Private-only container."
  }

  assert {
    condition     = output.containers["app"].public_endpoint == null
    error_message = "No public endpoint is exposed when it is disabled."
  }
}

run "rejects_container_privacy" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, privacy = "internal" } }
  }
}

run "rejects_container_sandbox" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, sandbox = "v3" } }
  }
}

run "rejects_container_protocol" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, protocol = "grpc" } }
  }
}

run "rejects_container_inverted_scale" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, min_scale = 5, max_scale = 2 } }
  }
}

run "rejects_container_zero_memory" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, memory_limit_mb = 0 } }
  }
}

run "rejects_container_two_thresholds" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, scaling_option = { cpu_usage_threshold = 70, memory_usage_threshold = 70 } } }
  }
}

run "rejects_container_probe_both" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, liveness_probe = { tcp = true, http_path = "/ping" } } }
  }
}

run "rejects_container_probe_none" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, startup_probe = {} } }
  }
}

run "rejects_container_no_endpoint" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa" } }
  }
}

run "rejects_container_bare_network_uuid" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, private_network_id = "11111111-1111-1111-1111-111111111111" } }
  }
}

run "rejects_container_tags" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, tags = ["production"] } }
  }
}

run "rejects_container_domain" {
  command = plan

  expect_failures = [var.containers]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, domains = ["not a host"] } }
  }
}

run "container_probe_scaling_domain" {
  command = plan

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, liveness_probe = { http_path = "/ping", interval = "5s" }, startup_probe = { tcp = true }, scaling_option = { concurrent_requests_threshold = 10 }, domains = ["app.example.com"] } }
  }

  assert {
    condition     = length(scaleway_container_domain.this) == 1 && contains(keys(scaleway_container_domain.this), "app/app.example.com")
    error_message = "One domain keyed owner/hostname."
  }

  assert {
    condition     = contains(keys(output.container_domains), "app/app.example.com")
    error_message = "container_domains output."
  }
}

run "container_secret_variables" {
  command = plan

  variables {
    containers                             = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_secret_environment_variables = { app = { API_KEY = "s" } }
  }

  assert {
    condition     = issensitive(scaleway_container.this["app"].secret_environment_variables)
    error_message = "Secret variables stay sensitive."
  }
}

run "rejects_container_secret_unknown_key" {
  command = plan

  expect_failures = [var.container_secret_environment_variables]

  variables {
    containers                             = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_secret_environment_variables = { other = { A = "b" } }
  }
}

run "container_cron_trigger" {
  command = plan

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, cron = { schedule = "0 4 * * *", timezone = "Europe/Paris" } } }
  }

  assert {
    condition     = contains(keys(output.container_triggers), "t")
    error_message = "Trigger output."
  }
}

run "container_sqs_trigger_with_credentials" {
  command = plan

  variables {
    containers                    = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers            = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, sqs = { endpoint = "https://sqs.mnq.fr-par.scaleway.com", queue_url = "https://q" } } }
    container_trigger_credentials = { t = { sqs_access_key = "a", sqs_secret_key = "b" } }
  }

  assert {
    condition     = length(scaleway_container_trigger.this) == 1
    error_message = "SQS trigger planned."
  }
}

run "container_nats_trigger_with_credentials" {
  command = plan

  variables {
    containers                    = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers            = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, nats = { subject = "s", server_urls = ["nats://x:4222"] } } }
    container_trigger_credentials = { t = { nats_credentials = "creds" } }
  }

  assert {
    condition     = length(scaleway_container_trigger.this) == 1
    error_message = "NATS trigger planned."
  }
}

run "rejects_sqs_trigger_without_credentials" {
  command = plan

  expect_failures = [scaleway_container_trigger.this["t"]]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, sqs = { endpoint = "https://s", queue_url = "https://q" } } }
  }
}

run "rejects_nats_trigger_without_credentials" {
  command = plan

  expect_failures = [scaleway_container_trigger.this["t"]]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, nats = { subject = "s", server_urls = ["nats://x:4222"] } } }
  }
}

run "rejects_trigger_unknown_container" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "ghost", destination = { http_path = "/", http_method = "get" }, cron = { schedule = "0 4 * * *", timezone = "UTC" } } }
  }
}

run "rejects_trigger_no_source" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "get" } } }
  }
}

run "rejects_trigger_two_sources" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "get" }, cron = { schedule = "0 4 * * *", timezone = "UTC" }, nats = { subject = "s", server_urls = ["nats://x"] } } }
  }
}

run "rejects_trigger_method" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "trace" }, cron = { schedule = "0 4 * * *", timezone = "UTC" } } }
  }
}

run "rejects_trigger_path" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "ping", http_method = "get" }, cron = { schedule = "0 4 * * *", timezone = "UTC" } } }
  }
}

run "rejects_trigger_cron_format" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "get" }, cron = { schedule = "* * *", timezone = "UTC" } } }
  }
}

run "rejects_trigger_timezone" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "get" }, cron = { schedule = "0 4 * * *", timezone = "" } } }
  }
}

run "rejects_trigger_tags" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "get" }, tags = ["x"], cron = { schedule = "0 4 * * *", timezone = "UTC" } } }
  }
}

run "rejects_trigger_key" {
  command = plan

  expect_failures = [var.container_triggers]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { "T_1" = { container = "app", destination = { http_path = "/", http_method = "get" }, cron = { schedule = "0 4 * * *", timezone = "UTC" } } }
  }
}

run "rejects_credentials_unknown_trigger" {
  command = plan

  expect_failures = [var.container_trigger_credentials]

  variables {
    containers                    = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_trigger_credentials = { ghost = { nats_credentials = "x" } }
  }
}

run "minimal_function" {
  command = plan

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
  }

  assert {
    condition     = length(scaleway_function_namespace.this) == 1 && contains(keys(scaleway_function_namespace.this), "tfmod")
    error_message = "One Functions namespace."
  }

  assert {
    condition = (scaleway_function.this["api"].privacy == "private" && scaleway_function.this["api"].http_option == "redirected" &&
    scaleway_function.this["api"].sandbox == "v2" && scaleway_function.this["api"].deploy)
    error_message = "Secure function defaults."
  }

  assert {
    condition     = scaleway_function.this["api"].zip_hash == filesha256("versions.tf")
    error_message = "zip_hash defaults to the file hash."
  }
}

run "function_explicit_hash" {
  command = plan

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", zip_hash = "abc" } }
  }

  assert {
    condition     = scaleway_function.this["api"].zip_hash == "abc"
    error_message = "Explicit hash wins."
  }
}

run "function_explicit_hash_missing_file" {
  command = plan

  variables {
    functions = { api = { runtime = "python313", handler = "h", zip_file = "does-not-exist.zip", zip_hash = "abc" } }
  }

  assert {
    condition     = scaleway_function.this["api"].zip_hash == "abc"
    error_message = "The file is not read when the hash is given."
  }
}

run "rejects_function_key" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { "A_1" = { runtime = "x", handler = "y", zip_file = "versions.tf" } }
  }
}

run "rejects_function_empty_runtime" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "", handler = "h", zip_file = "versions.tf" } }
  }
}

run "rejects_function_empty_handler" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "r", handler = "", zip_file = "versions.tf" } }
  }
}

run "rejects_function_privacy" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", privacy = "internal" } }
  }
}

run "rejects_function_sandbox" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", sandbox = "v3" } }
  }
}

run "rejects_function_http_option" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", http_option = "both" } }
  }
}

run "rejects_function_inverted_scale" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", min_scale = 5, max_scale = 2 } }
  }
}

run "rejects_function_zero_memory" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", memory_limit_mb = 0 } }
  }
}

run "rejects_function_bare_network_uuid" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", private_network_id = "11111111-1111-1111-1111-111111111111" } }
  }
}

run "rejects_function_tags" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", tags = ["production"] } }
  }
}

run "rejects_function_domain" {
  command = plan

  expect_failures = [var.functions]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", domains = ["not a host"] } }
  }
}

run "function_domain_private_network" {
  command = plan

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", domains = ["fn.example.com"], private_network_id = "fr-par/11111111-1111-1111-1111-111111111111" } }
  }

  assert {
    condition     = contains(keys(scaleway_function_domain.this), "api/fn.example.com") && contains(keys(output.function_domains), "api/fn.example.com")
    error_message = "One domain keyed owner/hostname."
  }
}

run "function_secret_variables" {
  command = plan

  variables {
    functions                             = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_secret_environment_variables = { api = { TOKEN = "s" } }
  }

  assert {
    condition     = issensitive(scaleway_function.this["api"].secret_environment_variables)
    error_message = "Secret variables stay sensitive."
  }
}

run "rejects_function_secret_unknown_key" {
  command = plan

  expect_failures = [var.function_secret_environment_variables]

  variables {
    functions                             = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_secret_environment_variables = { other = { A = "b" } }
  }
}

run "function_cron_default_args" {
  command = plan

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { nightly = { function = "api", schedule = "0 2 * * *" } }
  }

  assert {
    condition     = scaleway_function_cron.this["nightly"].args == "{}"
    error_message = "Default args."
  }
}

run "rejects_cron_unknown_function" {
  command = plan

  expect_failures = [var.function_crons]

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { n = { function = "ghost", schedule = "0 2 * * *" } }
  }
}

run "rejects_cron_schedule" {
  command = plan

  expect_failures = [var.function_crons]

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { n = { function = "api", schedule = "daily" } }
  }
}

run "rejects_cron_args" {
  command = plan

  expect_failures = [var.function_crons]

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { n = { function = "api", schedule = "0 2 * * *", args = "not json" } }
  }
}

run "rejects_cron_key" {
  command = plan

  expect_failures = [var.function_crons]

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { "N_1" = { function = "api", schedule = "0 2 * * *" } }
  }
}

run "function_sqs_and_nats_triggers" {
  command = plan

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_triggers = {
      q = { function = "api", sqs = { queue = "jobs" } }
      n = { function = "api", nats = { account_id = "acc", subject = "events" } }
    }
  }

  assert {
    condition     = length(scaleway_function_trigger.this) == 2 && length(output.function_triggers) == 2
    error_message = "Two triggers."
  }
}

run "rejects_function_trigger_unknown_function" {
  command = plan

  expect_failures = [var.function_triggers]

  variables {
    functions         = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_triggers = { t = { function = "ghost", sqs = { queue = "q" } } }
  }
}

run "rejects_function_trigger_no_source" {
  command = plan

  expect_failures = [var.function_triggers]

  variables {
    functions         = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_triggers = { t = { function = "api" } }
  }
}

run "rejects_function_trigger_two_sources" {
  command = plan

  expect_failures = [var.function_triggers]

  variables {
    functions         = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_triggers = { t = { function = "api", sqs = { queue = "q" }, nats = { account_id = "a", subject = "s" } } }
  }
}

run "rejects_function_trigger_key" {
  command = plan

  expect_failures = [var.function_triggers]

  variables {
    functions         = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_triggers = { "T_1" = { function = "api", sqs = { queue = "q" } } }
  }
}

run "minimal_job" {
  command = plan

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb" } }
  }

  assert {
    condition = (scaleway_job_definition.this["etl"].cpu_limit == 140 && scaleway_job_definition.this["etl"].memory_limit == 256 &&
    scaleway_job_definition.this["etl"].local_storage_capacity == 5120)
    error_message = "Default sizes."
  }

  assert {
    condition     = length(scaleway_container_namespace.this) == 0 && length(scaleway_function_namespace.this) == 0
    error_message = "Jobs need no namespace."
  }
}

run "rejects_job_key" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { "E_1" = { image_uri = "x" } }
  }
}

run "rejects_job_zero_cpu" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", cpu_limit = 0 } }
  }
}

run "rejects_job_timeout" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", timeout = "ten minutes" } }
  }
}

run "rejects_job_cron_schedule" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", cron = { schedule = "* *", timezone = "Europe/Paris" } } }
  }
}

run "rejects_job_cron_timezone" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", cron = { schedule = "0 2 * * *", timezone = "" } } }
  }
}

run "rejects_job_secret_id" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", secret_references = [{ secret_id = "nope", environment = "A" }] } }
  }
}

run "rejects_job_secret_both_targets" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", secret_references = [{ secret_id = "11111111-1111-1111-1111-111111111111", environment = "A", file = "/s" }] } }
  }
}

run "rejects_job_secret_no_target" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", secret_references = [{ secret_id = "11111111-1111-1111-1111-111111111111" }] } }
  }
}

run "rejects_job_secret_relative_file" {
  command = plan

  expect_failures = [var.jobs]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", secret_references = [{ secret_id = "11111111-1111-1111-1111-111111111111", file = "secrets/db" }] } }
  }
}

run "job_cron_and_secret_references" {
  command = plan

  variables {
    jobs = {
      etl = {
        image_uri       = "alpine@sha256:bbbb"
        timeout         = "30m"
        startup_command = ["sh"]
        args            = ["-c", "true"]
        cron            = { schedule = "0 2 * * *", timezone = "Europe/Paris" }
        secret_references = [
          { secret_id = "11111111-1111-1111-1111-111111111111", environment = "DB" },
          { secret_id = "fr-par/22222222-2222-2222-2222-222222222222", file = "/secrets/db", secret_version = "2" },
        ]
      }
    }
  }

  assert {
    condition     = length(scaleway_job_definition.this["etl"].cron) == 1 && length(scaleway_job_definition.this["etl"].secret_reference) == 2
    error_message = "Cron and two secret references."
  }

  assert {
    condition     = [for r in scaleway_job_definition.this["etl"].secret_reference : r.secret_version][0] == "latest"
    error_message = "secret_version defaults to latest."
  }
}

run "job_trigger" {
  command = plan

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { nightly = { job = "etl", schedule = "0 2 * * *", timezone = "Europe/Paris" } }
  }

  assert {
    condition     = contains(keys(scaleway_job_trigger.this), "nightly") && contains(keys(output.job_triggers), "nightly")
    error_message = "Trigger planned and exposed."
  }
}

run "rejects_job_trigger_unknown_job" {
  command = plan

  expect_failures = [var.job_triggers]

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { t = { job = "ghost", schedule = "0 2 * * *", timezone = "UTC" } }
  }
}

run "rejects_job_trigger_schedule" {
  command = plan

  expect_failures = [var.job_triggers]

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { t = { job = "etl", schedule = "daily", timezone = "UTC" } }
  }
}

run "rejects_job_trigger_timezone" {
  command = plan

  expect_failures = [var.job_triggers]

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { t = { job = "etl", schedule = "0 2 * * *", timezone = "" } }
  }
}

run "rejects_job_trigger_key" {
  command = plan

  expect_failures = [var.job_triggers]

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { "T_1" = { job = "etl", schedule = "0 2 * * *", timezone = "UTC" } }
  }
}

run "check_public_container" {
  command = plan

  expect_failures = [check.public_exposure]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, privacy = "public" } }
  }
}

run "check_public_function" {
  command = plan

  expect_failures = [check.public_exposure]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", privacy = "public" } }
  }
}

run "public_container_on_private_network_only_is_not_exposed" {
  command = plan

  variables {
    containers = { app = { image = "x", privacy = "public", private_network_id = "fr-par/11111111-1111-1111-1111-111111111111" } }
  }

  assert {
    condition     = length(local.public_resources) == 0
    error_message = "A public container without a public endpoint is not exposed."
  }
}

run "check_secret_like_container_env" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, environment_variables = { DB_PASSWORD = "x" } } }
  }
}

run "check_secret_like_function_env" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", environment_variables = { API_TOKEN = "x" } } }
  }
}

run "check_secret_like_job_env" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", environment_variables = { SECRET_KEY = "x" } } }
  }
}

run "check_secret_like_container_args" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, args = ["--password=hunter2"] } }
  }
}

run "check_secret_like_job_args" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    jobs = { etl = { image_uri = "alpine@sha256:bbbb", args = ["--api-key=abc"] } }
  }
}

run "check_secret_like_function_cron_args" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    functions      = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf" } }
    function_crons = { n = { function = "api", schedule = "0 2 * * *", args = "{\"token\": \"x\"}" } }
  }
}

run "check_secret_like_job_trigger_args" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    jobs         = { etl = { image_uri = "alpine@sha256:bbbb" } }
    job_triggers = { t = { job = "etl", schedule = "0 2 * * *", timezone = "UTC", args = ["--secret=x"] } }
  }
}

run "check_plaintext_http_container" {
  command = plan

  expect_failures = [check.plaintext_http]

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, https_connections_only = false } }
  }
}

run "check_plaintext_http_function" {
  command = plan

  expect_failures = [check.plaintext_http]

  variables {
    functions = { api = { runtime = "python313", handler = "handler.handle", zip_file = "versions.tf", http_option = "enabled" } }
  }
}

run "check_secret_like_trigger_headers" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, cron = { schedule = "0 4 * * *", timezone = "UTC", headers = { X-Api-Key = "abc" } } } }
  }
}

run "check_secret_like_trigger_body" {
  command = plan

  expect_failures = [check.secret_like_environment_variables]

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, cron = { schedule = "0 4 * * *", timezone = "UTC", body = "{\"password\": \"x\"}" } } }
  }
}

run "clean_trigger_headers_raise_no_check" {
  command = plan

  variables {
    containers         = { app = { image = "nginx@sha256:aaaa", public_endpoint = true } }
    container_triggers = { t = { container = "app", destination = { http_path = "/", http_method = "post" }, cron = { schedule = "0 4 * * *", timezone = "UTC", body = "{}", headers = { Content-Type = "application/json" } } } }
  }

  assert {
    condition     = length(local.secret_like_findings) == 0 && length(local.plaintext_http) == 0
    error_message = "No finding expected."
  }
}

run "clean_configuration_raises_no_check" {
  command = plan

  variables {
    containers = { app = { image = "nginx@sha256:aaaa", public_endpoint = true, environment_variables = { LOG_LEVEL = "info" }, args = ["--port", "8080"] } }
    jobs       = { etl = { image_uri = "alpine@sha256:bbbb", startup_command = ["sh"], args = ["-c", "echo done"] } }
  }

  assert {
    condition     = length(local.public_resources) == 0 && length(local.secret_like_findings) == 0
    error_message = "No finding expected."
  }
}
