output "containers" {
  description = "Containers with their endpoints."
  value       = module.serverless.containers
}

output "functions" {
  description = "Functions with their native domain."
  value       = module.serverless.functions
}

output "jobs" {
  description = "Job definitions."
  value       = module.serverless.jobs
}
