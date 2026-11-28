variable "suffix" {
  description = "Run suffix (CI pipeline ID or epoch); every name is tfmod-serverless-it-<suffix>."
  type        = string
}

variable "project_id" {
  description = "Project of the run (SCW_DEFAULT_PROJECT_ID)."
  type        = string
}

variable "container_secret" {
  description = "Sentinel sent as a container secret environment variable (lands in state, never in logs)."
  type        = string
  sensitive   = true
}

variable "job_secret" {
  description = "Sentinel written to Secret Manager with a write-only argument (never in state or plan)."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "smoke" {
  description = "Creates the dedicated IAM application, policy and API key of the authenticated smoke call. `false` in least-privilege mode, whose key never holds IAM rights."
  type        = bool
  default     = true
}
