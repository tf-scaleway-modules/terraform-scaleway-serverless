terraform {
  required_version = ">= 1.11.0" # OpenTofu/Terraform 1.11+ (write-only and ephemeral values)

  required_providers {
    scaleway = {
      source  = "scaleway/scaleway"
      version = "~> 2.93" # scaleway_job_trigger exists from 2.93.0
    }
  }
}
