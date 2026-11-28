# Scaleway Serverless: Containers, Functions and Jobs.
#
# Files (each product is a map input that defaults to empty):
#   main.tf       the Containers and Functions namespaces
#   containers.tf scaleway_container, scaleway_container_domain, scaleway_container_trigger
#   functions.tf  scaleway_function, scaleway_function_domain, scaleway_function_cron, scaleway_function_trigger
#   jobs.tf       scaleway_job_definition, scaleway_job_trigger
#   checks.tf     plan-time warnings
#   locals.tf     namespace gates, flattened domains, check inputs

resource "scaleway_container_namespace" "this" {
  for_each = local.container_namespaces

  name        = each.key
  description = "Serverless Containers of ${each.key}"
  project_id  = var.project_id
  region      = var.region
  tags        = var.tags
}

resource "scaleway_function_namespace" "this" {
  for_each = local.function_namespaces

  name        = each.key
  description = "Serverless Functions of ${each.key}"
  project_id  = var.project_id
  region      = var.region
  tags        = var.tags
}
