resource "scaleway_job_definition" "this" {
  for_each = var.jobs

  name                   = each.key
  image_uri              = each.value.image_uri
  description            = each.value.description
  cpu_limit              = each.value.cpu_limit
  memory_limit           = each.value.memory_limit_mb
  local_storage_capacity = each.value.local_storage_capacity
  startup_command        = length(each.value.startup_command) > 0 ? each.value.startup_command : null
  args                   = length(each.value.args) > 0 ? each.value.args : null
  timeout                = each.value.timeout
  env                    = length(each.value.environment_variables) > 0 ? each.value.environment_variables : null
  project_id             = var.project_id
  region                 = var.region

  dynamic "cron" {
    for_each = each.value.cron == null ? [] : [each.value.cron]

    content {
      schedule = cron.value.schedule
      timezone = cron.value.timezone
    }
  }

  # Only the reference reaches the state; the value stays in Secret Manager.
  dynamic "secret_reference" {
    for_each = each.value.secret_references

    content {
      secret_id      = secret_reference.value.secret_id
      secret_version = secret_reference.value.secret_version
      file           = secret_reference.value.file
      environment    = secret_reference.value.environment
    }
  }
}

resource "scaleway_job_trigger" "this" {
  for_each = var.job_triggers

  name              = each.key
  job_definition_id = scaleway_job_definition.this[each.value.job].id
  region            = var.region

  cron_config = {
    schedule        = each.value.schedule
    timezone        = each.value.timezone
    startup_command = length(each.value.startup_command) > 0 ? each.value.startup_command : null
    args            = length(each.value.args) > 0 ? each.value.args : null
  }
}
