resource "scaleway_function" "this" {
  for_each = var.functions

  name         = each.key
  namespace_id = local.function_namespace_id
  runtime      = each.value.runtime
  handler      = each.value.handler
  privacy      = each.value.privacy
  description  = each.value.description
  zip_file     = each.value.zip_file
  # The ternary is lazy: the file is only read when no hash is given. A new zip redeploys.
  zip_hash = each.value.zip_hash != null ? each.value.zip_hash : filesha256(each.value.zip_file)
  # A function that is not deployed never runs; the apply waits for the deployment.
  deploy                = true
  min_scale             = each.value.min_scale
  max_scale             = each.value.max_scale
  memory_limit          = each.value.memory_limit_mb
  timeout               = each.value.timeout
  http_option           = each.value.http_option
  sandbox               = each.value.sandbox
  private_network_id    = each.value.private_network_id
  environment_variables = length(each.value.environment_variables) > 0 ? each.value.environment_variables : null
  # DEVIATION(terraform-security): no write-only form in the provider; sensitive input, lands in state.
  secret_environment_variables = length(lookup(var.function_secret_environment_variables, each.key, {})) > 0 ? var.function_secret_environment_variables[each.key] : null
  project_id                   = var.project_id
  region                       = var.region
  tags                         = length(each.value.tags) > 0 ? each.value.tags : null
}

resource "scaleway_function_domain" "this" {
  for_each = local.function_domains

  function_id = scaleway_function.this[each.value.function].id
  hostname    = each.value.hostname
  region      = var.region
}

resource "scaleway_function_cron" "this" {
  for_each = var.function_crons

  name        = each.key
  function_id = scaleway_function.this[each.value.function].id
  schedule    = each.value.schedule
  args        = each.value.args
  region      = var.region
}

resource "scaleway_function_trigger" "this" {
  for_each = var.function_triggers

  name        = each.key
  function_id = scaleway_function.this[each.value.function].id
  description = each.value.description
  region      = var.region

  dynamic "sqs" {
    for_each = each.value.sqs == null ? [] : [each.value.sqs]

    content {
      queue      = sqs.value.queue
      project_id = sqs.value.project_id
      region     = sqs.value.region
    }
  }

  dynamic "nats" {
    for_each = each.value.nats == null ? [] : [each.value.nats]

    content {
      account_id = nats.value.account_id
      subject    = nats.value.subject
      project_id = nats.value.project_id
      region     = nats.value.region
    }
  }
}
