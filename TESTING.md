# Testing

Two suites: unit tests that never contact Scaleway, and an integration fixture that applies the module to a real project. Run the cheap checks first.

## Format, lint, validate, scan

```sh
tofu fmt -check -recursive
tflint --init && tflint --recursive
tofu init -backend=false && tofu validate
for d in examples/*/ tests/integration/; do (cd "$d" && tofu init -backend=false && tofu validate); done
mise run scan     # trivy config and fs
```

`pre-commit run -a` runs these hooks plus terraform-docs (README tables). CI runs the same in `validate:opentofu`, `validate:terraform`, `validate:examples`, `validate:tflint` and `security:trivy`.

## Unit tests

```sh
mise run test     # tofu test
```

`tests/main.tftest.hcl` uses `mock_provider "scaleway"` and `command = plan` only, so it needs no account and no network beyond `tofu init`. It covers every validation (a rejected-input run each), every precondition (SQS and NATS triggers without credentials), all three checks (`public_exposure`, `plaintext_http`, `secret_like_environment_variables`, including arguments of containers, jobs, job triggers and function crons, and the cron body and headers of container triggers), the namespace gates, secure defaults, the memory conversion, the lazy `zip_hash`, and the outputs. CI runs it in `validate:opentofu`.

## Integration tests

`tests/integration/` applies a lean scenario to a sandbox project; `tests/integration/run.sh` drives it (`mise run test-integration`, CI job `test:integration:scaleway`; never the unit suite):

0. a positive control of the sentinel search (planted in a plain file and in a zip it must be found, in a clean zip not) aborts the run before anything is created;
1. plan: two random sentinels are used, one as a container secret environment variable (kept by the provider in the state, so only the logs are checked) and one written to Secret Manager with `data_wo`; neither may appear in the plan, show, apply or destroy output, and the write-only one in neither the plan JSON nor the state (the saved plan file of the fixture holds the write-only value in the provider-private part of `scaleway_secret_version`, see SECURITY.md, so it is a secret and never leaves the temporary work directory);
2. apply; assertions with `scw` (the private-only container `internal`, the module default shape with a Private Network and no public endpoint, is `ready` with a private endpoint only; the container `app` and the function `ready`, `private`, sandbox `v2`, HTTPS only; job definition pins its image by digest, references the secret, has its trigger);
3. a smoke call: anonymous calls to the private container and function endpoints are rejected, and the key of a dedicated IAM application (created by the fixture, limited to `ContainersPrivateAccess` and `FunctionsPrivateAccess` on the project) is accepted; the owner key never reaches a workload and is not used for the call;
4. an empty second plan (`plan -detailed-exitcode` exits 0);
5. destroy, then a listing by prefix `tfmod-serverless-it-<CI pipeline ID or epoch>` that must be empty (it lists, it never deletes). The exit trap (`EXIT`, `INT`, `TERM`) destroys on failure; a failed destroy fails the run and prints the leftovers.

| Mode | Keys | What it proves |
|------|------|----------------|
| `owner` | `SCW_ACCESS_KEY`, `SCW_SECRET_KEY` | The whole flow above |
| `least` | `SCW_ACCESS_KEY_LEAST`, `SCW_SECRET_KEY_LEAST` (an IAM application with the permission sets of [SECURITY.md](SECURITY.md), never `IAMManager`); prints `SKIPPED` when unset | That the module needs no more than those permission sets; the fixture runs with `smoke = false` (no IAM objects, no authenticated smoke call) |

The fixture also creates a VPC, a Private Network and a secret (fixture-only, the least-privilege key holds the sets for them), and, in owner mode only (`smoke = true`), an IAM application, policy and key for the smoke call.

Cost and duration: about 10 to 20 minutes and under €0.10 (scale-to-zero workloads at the smallest sizes, no job run, a Secret Manager secret and an IAM application for minutes).

### Sandbox variables

`SCW_ACCESS_KEY`, `SCW_SECRET_KEY` and `SCW_DEFAULT_PROJECT_ID` are protected, masked CI variables of the repository scoped to the environment `scaleway-sandbox`, created by a maintainer; the job does not run without them. It runs on release tags and schedules, `resource_group: scaleway-sandbox`, with a 45-minute timeout.

### Running locally

Pass the keys for the command only, from your secret store, never through `export` or a file:

```sh
SCW_DEFAULT_PROJECT_ID=<project id> SCW_ACCESS_KEY=<key> SCW_SECRET_KEY="$(bao kv get -field=secret_key kv/scaleway/sandbox)" \
  mise run test-integration
```

`MODE=owner|least tests/integration/run.sh` runs a single mode. If a destroy fails, `run.sh` deletes everything in its work directory except the state and the provider directory (the plan file and outputs hold secret values), prints the path and the leftovers, and reports "listing failed" rather than "no leftovers" when a `scw` listing call fails.

## Known limitations (v1.0.0)

SQS/NATS container triggers and real custom domains are covered by unit tests only: they need a Messaging and Queuing account and an owned DNS zone, which the sandbox does not provide. `examples/complete` therefore does not apply them either.
