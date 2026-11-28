locals {
  # One namespace per product, only when the product has resources. The key is
  # the namespace name, so for_each needs no count.
  container_namespaces = length(var.containers) > 0 ? toset([var.name]) : toset([])
  function_namespaces  = length(var.functions) > 0 ? toset([var.name]) : toset([])

  # Read through one(): the sets hold zero or one element.
  container_namespace_id = one([for ns in scaleway_container_namespace.this : ns.id])
  function_namespace_id  = one([for ns in scaleway_function_namespace.this : ns.id])

  # Custom domains, flattened to "<owner>/<hostname>".
  container_domains = merge([
    for key, c in var.containers : {
      for host in c.domains : "${key}/${host}" => { container = key, hostname = host }
    }
  ]...)
  function_domains = merge([
    for key, f in var.functions : {
      for host in f.domains : "${key}/${host}" => { function = key, hostname = host }
    }
  ]...)

  # Effective project: the one the resources were created in, or the input.
  # try() only covers the case where no resource exists at all.
  project_id = try(concat(
    [for ns in scaleway_container_namespace.this : ns.project_id],
    [for ns in scaleway_function_namespace.this : ns.project_id],
    [for job in scaleway_job_definition.this : job.project_id],
  )[0], var.project_id)

  # Exposed on the internet: a public container with its default endpoint, or a public function.
  public_resources = concat(
    [for key, c in var.containers : "container ${key}" if c.privacy == "public" && c.public_endpoint],
    [for key, f in var.functions : "function ${key}" if f.privacy == "public"],
  )

  # Plain HTTP accepted: the HTTPS-only defaults were turned off.
  plaintext_http = concat(
    [for key, c in var.containers : "container ${key}" if !c.https_connections_only],
    [for key, f in var.functions : "function ${key}" if f.http_option == "enabled"],
  )

  # Names and values that look like a secret in places that are not secret.
  secret_pattern       = "(?i)(secret|passw(or)?d|token|key|credential)"
  secret_value_pattern = "(?i)(secret|passw(or)?d|token|api[_-]?key|credential|authorization)\\w*\\s*[=:\"]\\s*\\S"

  secret_like_findings = concat(
    flatten([for key, c in var.containers : [
      for k in keys(c.environment_variables) : "container ${key}: environment variable ${k}" if can(regex(local.secret_pattern, k))
    ]]),
    flatten([for key, f in var.functions : [
      for k in keys(f.environment_variables) : "function ${key}: environment variable ${k}" if can(regex(local.secret_pattern, k))
    ]]),
    flatten([for key, j in var.jobs : [
      for k in keys(j.environment_variables) : "job ${key}: environment variable ${k}" if can(regex(local.secret_pattern, k))
    ]]),
    [for key, c in var.containers : "container ${key}: command or args" if can(regex(local.secret_value_pattern, join(" ", concat(c.command, c.args))))],
    [for key, j in var.jobs : "job ${key}: startup_command or args" if can(regex(local.secret_value_pattern, join(" ", concat(j.startup_command, j.args))))],
    [for key, t in var.job_triggers : "job trigger ${key}: startup_command or args" if can(regex(local.secret_value_pattern, join(" ", concat(t.startup_command, t.args))))],
    [for key, t in var.container_triggers : "container trigger ${key}: cron body or headers" if t.cron != null && can(regex(local.secret_value_pattern, join(" ", concat([t.cron.body == null ? "" : t.cron.body], [for k, v in(t.cron.headers == null ? {} : t.cron.headers) : "${k}=${v}"]))))],
    [for key, c in var.function_crons : "function cron ${key}: args" if can(regex(local.secret_value_pattern, c.args))],
  )
}
