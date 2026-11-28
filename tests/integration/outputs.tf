output "prefix" {
  description = "Prefix of every resource of the run."
  value       = local.name
}

output "containers" {
  description = "Containers of the module."
  value       = module.serverless.containers
}

output "functions" {
  description = "Functions of the module."
  value       = module.serverless.functions
}

output "jobs" {
  description = "Job definitions of the module."
  value       = module.serverless.jobs
}

output "job_triggers" {
  description = "Job triggers of the module."
  value       = module.serverless.job_triggers
}

output "smoke_secret_key" {
  description = "Secret key of the smoke application (null without the smoke toggle), used by run.sh through stdin only."
  value       = one(scaleway_iam_api_key.smoke[*].secret_key)
  sensitive   = true
}
