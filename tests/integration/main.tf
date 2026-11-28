# Lean fixture of the module, applied by run.sh against a real project. Every
# name starts with the run prefix; everything is destroyed with it.
locals {
  name = "tfmod-serverless-it-${var.suffix}"
  tags = ["purpose=module-test"]
  # Pinned by digest: NGINX Inc unprivileged nginx (non-root, port 8080) and the Docker Official alpine image.
  container_image = "docker.io/nginxinc/nginx-unprivileged@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6"
  job_image       = "docker.io/library/alpine@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf"
}

data "scaleway_account_project" "this" {
  count = var.smoke ? 1 : 0

  project_id = var.project_id
}

# A dedicated identity for the smoke call: it can only call private containers
# and functions of this project. The owner key never reaches a workload.
resource "scaleway_iam_application" "smoke" {
  count = var.smoke ? 1 : 0

  name            = "${local.name}-smoke"
  description     = "Calls the private test workloads of one run"
  organization_id = data.scaleway_account_project.this[0].organization_id
  tags            = local.tags
}

resource "scaleway_iam_policy" "smoke" {
  count = var.smoke ? 1 : 0

  name            = "${local.name}-smoke"
  application_id  = scaleway_iam_application.smoke[0].id
  organization_id = data.scaleway_account_project.this[0].organization_id
  tags            = local.tags

  rule {
    project_ids          = [var.project_id]
    permission_set_names = ["ContainersPrivateAccess", "FunctionsPrivateAccess"]
  }
}

resource "scaleway_iam_api_key" "smoke" {
  count = var.smoke ? 1 : 0

  application_id     = scaleway_iam_application.smoke[0].id
  default_project_id = var.project_id
  description        = "${local.name} smoke"
}

resource "scaleway_vpc" "this" {
  name       = local.name
  project_id = var.project_id
  tags       = local.tags
}

resource "scaleway_vpc_private_network" "this" {
  name       = local.name
  vpc_id     = scaleway_vpc.this.id
  project_id = var.project_id
  tags       = local.tags
}

resource "scaleway_secret" "job" {
  name       = "${local.name}-job"
  project_id = var.project_id
  tags       = local.tags
}

resource "scaleway_secret_version" "job" {
  secret_id       = scaleway_secret.job.id
  data_wo         = var.job_secret
  data_wo_version = 1
}

data "archive_file" "function" {
  type        = "zip"
  source_dir  = "${path.module}/function"
  output_path = "${path.module}/function.zip"
}

module "serverless" {
  source = "../.."

  name       = local.name
  project_id = var.project_id
  tags       = local.tags

  containers = {
    # The module default shape: no internet endpoint, a private endpoint on a Private Network.
    internal = {
      image              = local.container_image
      port               = 8080
      cpu_limit          = 70
      memory_limit_mb    = 128
      min_scale          = 0
      max_scale          = 1
      private_network_id = scaleway_vpc_private_network.this.id
      tags               = local.tags
    }
    # Reachable on the internet (still token-protected): the target of the smoke call.
    app = {
      image           = local.container_image
      port            = 8080
      cpu_limit       = 70
      memory_limit_mb = 128
      min_scale       = 0
      max_scale       = 1
      public_endpoint = true
      tags            = local.tags
    }
  }

  container_secret_environment_variables = {
    app = { IT_SENTINEL = var.container_secret }
  }

  functions = {
    api = {
      runtime         = "python313"
      handler         = "handler.handle"
      zip_file        = data.archive_file.function.output_path
      zip_hash        = data.archive_file.function.output_sha256
      memory_limit_mb = 128
      timeout         = 10
      min_scale       = 0
      max_scale       = 1
      tags            = local.tags
    }
  }

  jobs = {
    etl = {
      image_uri       = local.job_image
      startup_command = ["sh", "-c"]
      args            = ["echo done"]
      timeout         = "5m"
      secret_references = [
        { secret_id = scaleway_secret.job.id, environment = "JOB_SECRET" },
      ]
    }
  }

  # A yearly schedule: the trigger exists but never fires during the run.
  job_triggers = {
    etl-yearly = { job = "etl", schedule = "0 0 1 1 *", timezone = "Europe/Paris" }
  }

  depends_on = [scaleway_secret_version.job]
}
