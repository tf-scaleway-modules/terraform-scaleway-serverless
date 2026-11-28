# One container, private (an IAM token is needed to call it), on the default
# public endpoint. The image is pinned by digest.
module "serverless" {
  source = "../.."

  name = "serverless-minimal"

  containers = {
    app = {
      image           = "docker.io/nginxinc/nginx-unprivileged@sha256:5d8bb9437d74a600ec5dbf90c035451c724dc33eac8d3a71078f6f8612c345f6"
      port            = 8080
      public_endpoint = true
    }
  }
}
