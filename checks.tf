# Plan-time warnings: legal but risky configurations. Hard rules are variable
# validations and resource preconditions.

check "public_exposure" {
  assert {
    condition     = length(local.public_resources) == 0
    error_message = "Reachable from the internet without an IAM token: ${join(", ", local.public_resources)}. Use privacy = \"private\" unless it must be public."
  }
}

check "secret_like_environment_variables" {
  assert {
    condition     = length(local.secret_like_findings) == 0
    error_message = "Looks like a secret in plain text (${join("; ", local.secret_like_findings)}). Use the secret environment variable inputs or, for jobs, secret_references to Secret Manager."
  }
}

check "plaintext_http" {
  assert {
    condition     = length(local.plaintext_http) == 0
    error_message = "Plain HTTP is accepted (https_connections_only = false or http_option = \"enabled\"): ${join(", ", local.plaintext_http)}. Keep HTTPS only unless a client cannot use it."
  }
}
