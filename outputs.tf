output "project_id" {
  description = "Project in which the resources were created (the project_id input, or the provider default when null)."
  value       = local.project_id
}

output "container_namespace_id" {
  description = "ID of the Containers namespace, or null when no container is requested."
  value       = local.container_namespace_id
}

output "containers" {
  description = "Containers by key: id, name, region, status, and the public endpoint (null unless `public_endpoint = true`) and the private endpoint (null without a private network)."
  value = { for key, c in scaleway_container.this : key => {
    id     = c.id
    name   = c.name
    region = c.region
    status = c.status
    # The API still reports a URL when the default public endpoint is disabled: null then.
    public_endpoint  = var.containers[key].public_endpoint ? c.public_endpoint : null
    private_endpoint = c.private_endpoint
  } }
}

output "container_domains" {
  description = "Custom domains of containers by `<container>/<hostname>`: id and hostname."
  value       = { for key, d in scaleway_container_domain.this : key => { id = d.id, hostname = d.hostname } }
}

output "container_triggers" {
  description = "Container triggers by key: id."
  value       = { for key, t in scaleway_container_trigger.this : key => { id = t.id } }
}

output "function_namespace_id" {
  description = "ID of the Functions namespace, or null when no function is requested."
  value       = local.function_namespace_id
}

output "functions" {
  description = "Functions by key: id, name, region and the native domain name."
  value = { for key, f in scaleway_function.this : key => {
    id          = f.id
    name        = f.name
    region      = f.region
    domain_name = f.domain_name
  } }
}

output "function_domains" {
  description = "Custom domains of functions by `<function>/<hostname>`: id and hostname."
  value       = { for key, d in scaleway_function_domain.this : key => { id = d.id, hostname = d.hostname } }
}

output "function_crons" {
  description = "Function crons by key: id."
  value       = { for key, c in scaleway_function_cron.this : key => { id = c.id } }
}

output "function_triggers" {
  description = "Function triggers by key: id."
  value       = { for key, t in scaleway_function_trigger.this : key => { id = t.id } }
}

output "jobs" {
  description = "Job definitions by key: id, name and region."
  value       = { for key, j in scaleway_job_definition.this : key => { id = j.id, name = j.name, region = j.region } }
}

output "job_triggers" {
  description = "Job triggers by key: id."
  value       = { for key, t in scaleway_job_trigger.this : key => { id = t.id } }
}
