terraform {
  required_version = ">= 1.11.0"

  # Local state, kept in a temporary directory by run.sh.
  backend "local" {}

  required_providers {
    scaleway = {
      source  = "scaleway/scaleway"
      version = "~> 2.93"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}
