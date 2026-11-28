resource "scaleway_container" "this" {
  for_each = var.containers

  name         = each.key
  namespace_id = local.container_namespace_id
  image        = each.value.image
  description  = each.value.description
  port         = each.value.port
  cpu_limit    = each.value.cpu_limit
  # The provider reads the limit back in bytes (scw.MB = 1,000,000).
  memory_limit_bytes     = each.value.memory_limit_mb == null ? null : each.value.memory_limit_mb * 1000 * 1000
  min_scale              = each.value.min_scale
  max_scale              = each.value.max_scale
  timeout                = each.value.timeout
  privacy                = each.value.privacy
  protocol               = each.value.protocol
  https_connections_only = each.value.https_connections_only
  sandbox                = each.value.sandbox
  command                = length(each.value.command) > 0 ? each.value.command : null
  args                   = length(each.value.args) > 0 ? each.value.args : null
  registry_sha256        = each.value.registry_sha256
  environment_variables  = length(each.value.environment_variables) > 0 ? each.value.environment_variables : null
  # DEVIATION(terraform-security): no write-only form in the provider; sensitive input, lands in state.
  secret_environment_variables = length(lookup(var.container_secret_environment_variables, each.key, {})) > 0 ? var.container_secret_environment_variables[each.key] : null
  private_network_id           = each.value.private_network_id
  # No internet endpoint unless asked; the private endpoint follows the network.
  enable_default_public_endpoint = each.value.public_endpoint
  enable_private_endpoint        = each.value.private_network_id != null
  region                         = var.region

  dynamic "liveness_probe" {
    for_each = each.value.liveness_probe == null ? [] : [each.value.liveness_probe]

    content {
      tcp               = liveness_probe.value.tcp ? true : null
      failure_threshold = liveness_probe.value.failure_threshold
      interval          = liveness_probe.value.interval
      timeout           = liveness_probe.value.timeout

      dynamic "http" {
        for_each = liveness_probe.value.http_path == null ? [] : [liveness_probe.value.http_path]

        content {
          path = http.value
        }
      }
    }
  }

  dynamic "startup_probe" {
    for_each = each.value.startup_probe == null ? [] : [each.value.startup_probe]

    content {
      tcp               = startup_probe.value.tcp ? true : null
      failure_threshold = startup_probe.value.failure_threshold
      interval          = startup_probe.value.interval
      timeout           = startup_probe.value.timeout

      dynamic "http" {
        for_each = startup_probe.value.http_path == null ? [] : [startup_probe.value.http_path]

        content {
          path = http.value
        }
      }
    }
  }

  dynamic "scaling_option" {
    for_each = each.value.scaling_option == null ? [] : [each.value.scaling_option]

    content {
      concurrent_requests_threshold = scaling_option.value.concurrent_requests_threshold
      cpu_usage_threshold           = scaling_option.value.cpu_usage_threshold
      memory_usage_threshold        = scaling_option.value.memory_usage_threshold
    }
  }
}

resource "scaleway_container_domain" "this" {
  for_each = local.container_domains

  container_id = scaleway_container.this[each.value.container].id
  hostname     = each.value.hostname
  region       = var.region
}

resource "scaleway_container_trigger" "this" {
  for_each = var.container_triggers

  name         = each.key
  container_id = scaleway_container.this[each.value.container].id
  description  = each.value.description
  tags         = length(each.value.tags) > 0 ? each.value.tags : null
  region       = var.region

  destination_config {
    http_path   = each.value.destination.http_path
    http_method = each.value.destination.http_method
  }

  dynamic "cron" {
    for_each = each.value.cron == null ? [] : [each.value.cron]

    content {
      schedule = cron.value.schedule
      timezone = cron.value.timezone
      body     = cron.value.body
      headers  = cron.value.headers
    }
  }

  # DEVIATION(terraform-security): the provider has no write-only form for these credentials.
  # try() only avoids an opaque error when the entry is missing; the precondition reports it.
  dynamic "sqs" {
    for_each = each.value.sqs == null ? [] : [each.value.sqs]

    content {
      endpoint   = sqs.value.endpoint
      queue_url  = sqs.value.queue_url
      access_key = try(var.container_trigger_credentials[each.key].sqs_access_key, null)
      secret_key = try(var.container_trigger_credentials[each.key].sqs_secret_key, null)
      project_id = sqs.value.project_id
      region     = sqs.value.region
    }
  }

  dynamic "nats" {
    for_each = each.value.nats == null ? [] : [each.value.nats]

    content {
      subject                  = nats.value.subject
      server_urls              = nats.value.server_urls
      credentials_file_content = try(var.container_trigger_credentials[each.key].nats_credentials, null)
      project_id               = nats.value.project_id
      region                   = nats.value.region
    }
  }

  lifecycle {
    precondition {
      condition = each.value.sqs == null || (
        try(var.container_trigger_credentials[each.key].sqs_access_key, null) != null &&
        try(var.container_trigger_credentials[each.key].sqs_secret_key, null) != null
      )
      error_message = "The SQS trigger needs sqs_access_key and sqs_secret_key in container_trigger_credentials under the same key."
    }

    precondition {
      condition     = each.value.nats == null || try(var.container_trigger_credentials[each.key].nats_credentials, null) != null
      error_message = "The NATS trigger needs nats_credentials in container_trigger_credentials under the same key."
    }
  }
}
