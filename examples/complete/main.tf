# Every feature that can be applied without a DNS zone or a Messaging and
# Queuing account: SQS/NATS triggers and custom domains are covered by the unit
# tests only (see TESTING.md). Names carry the test prefix and tag.
locals {
  name = "tfmod-serverless-it-complete"
  tags = ["purpose=module-test"]
  # Pinned by digest: NGINX Inc unprivileged nginx (non-root, port 8080) and the Docker Official alpine image.
  container_image = "docker.io/nginxinc/nginx-unprivileged@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6"
  job_image       = "docker.io/library/alpine@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf"
}

resource "scaleway_vpc" "this" {
  name = local.name
  tags = local.tags
}

resource "scaleway_vpc_private_network" "this" {
  name   = local.name
  vpc_id = scaleway_vpc.this.id
  tags   = local.tags
}

# The job reads this secret from Secret Manager; the payload is write-only, so
# it never reaches the state.
ephemeral "random_password" "job" {
  length = 32
}

resource "scaleway_secret" "job" {
  name = "${local.name}-job"
  tags = local.tags
}

resource "scaleway_secret_version" "job" {
  secret_id       = scaleway_secret.job.id
  data_wo         = ephemeral.random_password.job.result
  data_wo_version = 1
}

data "archive_file" "function" {
  type        = "zip"
  source_dir  = "${path.module}/function"
  output_path = "${path.module}/function.zip"
}

module "serverless" {
  source = "../.."

  name = local.name
  tags = local.tags

  containers = {
    app = {
      image                 = local.container_image
      port                  = 8080
      cpu_limit             = 70
      memory_limit_mb       = 128
      min_scale             = 0
      max_scale             = 2
      timeout               = 30
      private_network_id    = scaleway_vpc_private_network.this.id
      public_endpoint       = true
      environment_variables = { LOG_LEVEL = "info" }
      liveness_probe        = { http_path = "/" }
      startup_probe         = { http_path = "/" }
      scaling_option        = { concurrent_requests_threshold = 20 }
      tags                  = local.tags
    }
  }

  container_triggers = {
    app-yearly = {
      container   = "app"
      destination = { http_path = "/", http_method = "get" }
      cron        = { schedule = "0 0 1 1 *", timezone = "Europe/Paris" }
      tags        = local.tags
    }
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
      max_scale       = 2
      tags            = local.tags
    }
  }

  function_crons = {
    api-yearly = { function = "api", schedule = "0 0 1 1 *" }
  }

  jobs = {
    etl = {
      image_uri       = local.job_image
      startup_command = ["sh", "-c"]
      args            = ["echo done"]
      timeout         = "5m"
      cron            = { schedule = "0 0 1 1 *", timezone = "Europe/Paris" }
      secret_references = [
        { secret_id = scaleway_secret.job.id, environment = "JOB_SECRET" },
      ]
    }
  }

  job_triggers = {
    etl-yearly = { job = "etl", schedule = "0 0 2 1 *", timezone = "Europe/Paris" }
  }

  # The secret version must exist before the job can resolve `latest`.
  depends_on = [scaleway_secret_version.job]
}
