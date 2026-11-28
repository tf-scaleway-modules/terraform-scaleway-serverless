#!/usr/bin/env bash
# Integration test of the module against a real Scaleway project (terraform-testing).
#
#   MODE=owner tests/integration/run.sh   owner keys
#   MODE=least tests/integration/run.sh   least-privilege keys (permission sets of SECURITY.md)
#
# Environment:
#   SCW_ACCESS_KEY, SCW_SECRET_KEY   keys of the mode (read by tofu and scw, never passed as arguments)
#   SCW_DEFAULT_PROJECT_ID           project of the run (a sandbox project)
#   RUN_SUFFIX                       optional, default the epoch (the CI workflow passes the run ID)
#
# It plans (two random sentinels: one sent as a container secret environment
# variable, which the provider keeps in the state, one written to Secret
# Manager with a write-only argument), applies the lean fixture, asserts on the
# server with scw and with a smoke call made with the key of a dedicated IAM
# application (never the owner key), requires an empty second plan, destroys,
# and lists the leftovers by prefix. Everything is destroyed on exit, also on
# failure or interruption. No credential or sentinel is printed or passed in an
# argument list; the leftover check only lists, it never deletes.
set -euo pipefail
set +x

mode=${MODE:?set MODE to owner or least}
case $mode in
  owner) ;;
  least)
    if [ -z "${SCW_ACCESS_KEY_LEAST:-}" ] || [ -z "${SCW_SECRET_KEY_LEAST:-}" ]; then
      echo "integration[least]: SKIPPED, SCW_ACCESS_KEY_LEAST / SCW_SECRET_KEY_LEAST are not set (TESTING.md)"
      exit 0
    fi
    export SCW_ACCESS_KEY=$SCW_ACCESS_KEY_LEAST SCW_SECRET_KEY=$SCW_SECRET_KEY_LEAST
    ;;
  *)
    echo "integration[$mode]: FAIL: MODE must be owner or least" >&2
    exit 1
    ;;
esac
: "${SCW_ACCESS_KEY:?set SCW_ACCESS_KEY (see TESTING.md)}"
: "${SCW_SECRET_KEY:?set SCW_SECRET_KEY}"
project_id=${SCW_DEFAULT_PROJECT_ID:?set SCW_DEFAULT_PROJECT_ID}
export SCW_DEFAULT_REGION=fr-par

suffix=$(printf '%s' "${RUN_SUFFIX:-${CI_PIPELINE_ID:-$(date +%s)}}" | tr -c 'a-z0-9-' '-')
suffix=${suffix%-}
prefix=tfmod-serverless-it-$suffix

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
dir=$root/tests/integration
work=$(mktemp -d)
chmod 700 "$work"
state=$work/terraform.tfstate
export TF_IN_AUTOMATION=1 TF_INPUT=0 TF_DATA_DIR=$work/.terraform

log() { echo "integration[$mode]: $*"; }
fail() {
  echo "integration[$mode]: FAIL: $*" >&2
  exit 1
}

# Sentinels live in files (for grep -f and the zip check); never in argv.
rand() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }
printf '%s' "it-state-$(rand)" >"$work/sentinel_state"
printf '%s' "it-wo-$(rand)" >"$work/sentinel_wo"
TF_VAR_container_secret=$(<"$work/sentinel_state")
TF_VAR_job_secret=$(<"$work/sentinel_wo")
export TF_VAR_container_secret TF_VAR_job_secret
export TF_VAR_suffix=$suffix TF_VAR_project_id=$project_id
# The least-privilege key never holds IAM rights (SECURITY.md): no IAM objects
# and no authenticated smoke call in that mode.
if [ "$mode" = owner ]; then smoke=true; else smoke=false; fi
export TF_VAR_smoke=$smoke

# Prints a file without any line holding a sentinel.
safe_cat() { grep -vF -f "$work/sentinel_state" -f "$work/sentinel_wo" "$1" || true; }

tofu_run() { tofu -chdir="$dir" "$@"; }

# The names of everything the run may have created, listed (never deleted).
# Returns 1 when a listing call fails: an unreadable listing is not "no leftovers".
list_leftovers() {
  local cmd out rc=0
  local -a cmds=("container namespace" "container container" "function namespace" "function function" "jobs definition" "secret secret")
  $smoke && cmds+=("iam application" "iam policy")
  for cmd in "${cmds[@]}"; do
    # shellcheck disable=SC2086 # $cmd is a fixed two-word scw command
    if ! out=$(scw $cmd list -o json 2>/dev/null); then
      echo "  listing failed: scw $cmd list"
      rc=1
      continue
    fi
    printf '%s' "$out" | python3 -I -c '
import json, sys
prefix, label = sys.argv[1:]
for item in json.load(sys.stdin):
    if item.get("name", "").startswith(prefix):
        print("  %s: %s (%s)" % (label, item["name"], item["id"]))' "$prefix" "$cmd" || rc=1
  done
  return "$rc"
}

destroyed=false
cleanup() {
  local rc=$?
  trap - EXIT INT TERM
  set +e
  if ! $destroyed && [ -f "$state" ]; then
    log "destroying"
    if ! tofu_run destroy -no-color -auto-approve >"$work/destroy.txt" 2>&1; then
      safe_cat "$work/destroy.txt" >&2
      # Keep only what a manual destroy needs (the state and the provider
      # directory); the plan file and the outputs hold secret values.
      find "$work" -mindepth 1 -maxdepth 1 ! -name terraform.tfstate ! -name .terraform -exec rm -rf {} +
      echo "integration[$mode]: destroy failed; state kept in $work (TF_DATA_DIR=$work/.terraform): rerun the destroy from it with any value for the sensitive TF_VAR_* inputs, or delete the resources prefixed $prefix by hand" >&2
      list_leftovers >&2
      exit 1
    fi
    destroyed=true
  fi
  local left lrc=0
  left=$(list_leftovers) || lrc=1
  if [ -n "$left" ]; then
    echo "integration[$mode]: leftovers or listing problems for prefix $prefix:" >&2
    echo "$left" >&2
  fi
  if [ "$lrc" -ne 0 ]; then
    echo "integration[$mode]: listing failed, leftovers unknown" >&2
    rc=1
  elif [ -n "$left" ]; then
    rc=1
  fi
  rm -rf "$work"
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# True when the sentinels of files $@ are all absent.
sentinels_absent() { ! grep -qF -f "$work/sentinel_state" -f "$work/sentinel_wo" "$@"; }

# Searches the sentinels of file $2 in $1: a plain file, or every member of a
# zip (plan files are zips) except the members named in $3.. . Exit 0 when found.
sentinel_found() {
  python3 -I - "$@" <<'PY'
import sys, zipfile
target, sentinel_file, skip = sys.argv[1], sys.argv[2], set(sys.argv[3:])
needle = open(sentinel_file, "rb").read()
if zipfile.is_zipfile(target):
    with zipfile.ZipFile(target) as z:
        data = [z.read(n) for n in z.namelist() if n not in skip]
else:
    data = [open(target, "rb").read()]
sys.exit(0 if any(needle in d for d in data) else 1)
PY
}

# Positive control: the search must find a sentinel planted in a plain file and
# in a zip member, and must not find it in a clean zip; otherwise a "clean"
# result proves nothing and the run aborts before anything is created.
search_control() {
  printf 'x %s y' "$(<"$work/sentinel_wo")" >"$work/plant.txt"
  python3 -I - "$work/plant.zip" "$work/sentinel_wo" "$work/clean.zip" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("tfplan", b"a " + open(sys.argv[2], "rb").read() + b" b")
with zipfile.ZipFile(sys.argv[3], "w") as z:
    z.writestr("tfplan", b"nothing here")
PY
  sentinel_found "$work/plant.txt" "$work/sentinel_wo" || return 1
  sentinel_found "$work/plant.zip" "$work/sentinel_wo" || return 1
  ! sentinel_found "$work/clean.zip" "$work/sentinel_wo" || return 1
  ! sentinel_found "$work/plant.zip" "$work/sentinel_wo" tfplan || return 1
}

# Field $2 (dotted path) of the JSON on stdin.
jget() {
  python3 -I -c '
import json, sys
v = json.load(sys.stdin)
for part in sys.argv[1].split("."):
    v = v[int(part)] if isinstance(v, list) else v[part]
print(v)' "$1"
}

# The UUID of a regional ID.
uuid_of() { printf '%s' "${1##*/}"; }

# HTTP status of a GET on $1; with $2 non-empty, the token held in the
# variable named $2 is sent, read from stdin, never from argv.
http_code() {
  local url=$1 var=${2:-}
  if [ -n "$var" ]; then
    printf 'header = "X-Auth-Token: %s"\n' "${!var}" |
      curl --config - -sS -o /dev/null -w '%{http_code}' --max-time 30 "$url" || true
  else
    curl -sS -o /dev/null -w '%{http_code}' --max-time 30 "$url" || true
  fi
}

# Retries http_code until it returns 2xx (a cold start or a new key can take a while).
authorized() {
  local code
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    code=$(http_code "$@")
    case $code in 2??) return 0 ;; esac
    sleep 10
  done
  echo "integration[$mode]: last status $code" >&2
  return 1
}

log "prefix $prefix"
search_control || fail "the sentinel search does not find a planted sentinel (positive control)"
log "sentinel search positive control passed"
tofu_run init -no-color -backend-config="path=$state" >"$work/init.txt" 2>&1 || {
  safe_cat "$work/init.txt" >&2
  fail "init"
}

# 1. Plan: no secret in the human-readable output and the write-only value not in
# the plan JSON. The state sentinel is expected in the plan JSON and in the
# state (DEVIATION(terraform-security)), so only the logs are checked for it.
# The saved plan file is a secret too (the provider keeps the write-only value
# in its private plan data, see SECURITY.md): it stays in the work directory,
# is never uploaded and is removed on exit.
tofu_run plan -no-color -out="$work/plan.bin" >"$work/plan.txt" 2>&1 || {
  safe_cat "$work/plan.txt" >&2
  fail "plan"
}
tofu_run show -no-color "$work/plan.bin" >"$work/show.txt"
tofu_run show -json "$work/plan.bin" >"$work/show.json"
sentinels_absent "$work/plan.txt" "$work/show.txt" || fail "a secret value appears in plan output"
grep -qF -f "$work/sentinel_wo" "$work/show.json" && fail "the write-only secret appears in the plan JSON"
# Every member of the plan archive except tfplan (config, schemas, state) is clean;
# tfplan itself is a secret (see above), so it is not asserted.
sentinel_found "$work/plan.bin" "$work/sentinel_wo" tfplan && fail "the write-only secret appears in a plan archive member"
sentinel_found "$work/plan.bin" "$work/sentinel_state" tfplan && fail "a secret appears in a plan archive member"
log "plan keeps the secrets out of its output and the write-only secret out of the plan JSON"

# 2. Apply.
SECONDS=0
tofu_run apply -no-color -auto-approve "$work/plan.bin" >"$work/apply.txt" 2>&1 || {
  safe_cat "$work/apply.txt" >&2
  fail "apply"
}
sentinels_absent "$work/apply.txt" || fail "a secret value appears in apply output"
log "applied in ${SECONDS}s"

tofu_run state pull >"$work/state.json"
grep -qF -f "$work/sentinel_wo" "$work/state.json" && fail "the write-only secret appears in the state"
log "the write-only secret is not in the state"

# 3. Server-side assertions.
tofu_run output -json containers >"$work/containers.json"
tofu_run output -json functions >"$work/functions.json"
tofu_run output -json jobs >"$work/jobs.json"
tofu_run output -json job_triggers >"$work/job_triggers.json"

container_id=$(uuid_of "$(jget app.id <"$work/containers.json")")
function_id=$(uuid_of "$(jget api.id <"$work/functions.json")")
job_id=$(uuid_of "$(jget etl.id <"$work/jobs.json")")

scw container container get "$container_id" -o json >"$work/container.json"
python3 -I - "$work/container.json" <<'PY' || fail "container settings"
import json, sys
c = json.load(open(sys.argv[1]))
assert c["status"] == "ready", "status %s" % c["status"]
assert c["privacy"] == "private", "privacy %s" % c["privacy"]
assert c["sandbox"] == "v2", "sandbox %s" % c["sandbox"]
assert c.get("https_connections_only") is True, "https_connections_only"
PY
internal_id=$(uuid_of "$(jget internal.id <"$work/containers.json")")
scw container container get "$internal_id" -o json >"$work/internal.json"
python3 -I - "$work/internal.json" "$work/containers.json" <<'PY' || fail "private-only container"
import json, sys
c = json.load(open(sys.argv[1]))
o = json.load(open(sys.argv[2]))["internal"]
assert c["status"] == "ready", "status %s" % c["status"]
assert c["privacy"] == "private", "privacy %s" % c["privacy"]
assert c.get("private_network_id"), "no private network; keys: %s" % sorted(c)
assert o["private_endpoint"], "no private endpoint"
assert not o["public_endpoint"], "a public endpoint exists: %s" % o["public_endpoint"]
assert c.get("default_public_endpoint_enabled") is False, "default public endpoint enabled; keys: %s" % sorted(c)
PY
log "the private-only container (module default shape) is ready with a private endpoint and no public endpoint"
scw function function get "$function_id" -o json >"$work/function.json"
python3 -I - "$work/function.json" <<'PY' || fail "function settings"
import json, sys
f = json.load(open(sys.argv[1]))
assert f["status"] == "ready", "status %s" % f["status"]
assert f["privacy"] == "private", "privacy %s" % f["privacy"]
assert f["sandbox"] == "v2", "sandbox %s" % f["sandbox"]
assert f["http_option"] == "redirected", "http_option %s" % f["http_option"]
PY
log "container and function are ready, private, sandbox v2, HTTPS only"

scw jobs definition get "$job_id" -o json >"$work/job.json"
python3 -I - "$work/job.json" <<'PY' || fail "job definition"
import json, sys
j = json.load(open(sys.argv[1]))
assert "@sha256:" in j["image_uri"], "image not pinned by digest"
PY
scw jobs secret list "job-definition-id=$job_id" -o json | python3 -I -c '
import json, sys
r = json.load(sys.stdin)
# The CLI wraps the list in an object ({"secrets": [...], "total_count": n}).
if isinstance(r, dict):
    r = next(v for v in r.values() if isinstance(v, list))
assert len(r) == 1, "expected one secret reference, got %d" % len(r)' || fail "job secret reference"
scw jobs trigger list "job-definition-id=$job_id" -o json | python3 -I -c '
import json, sys
t = json.load(sys.stdin)
assert len(t) == 1, "expected one trigger, got %d" % len(t)' || fail "job trigger"
log "job definition pins its image by digest, references the secret, and has its trigger"

# 4. Smoke call: the private endpoints reject an anonymous call and accept the
# key of the dedicated application.
# shellcheck disable=SC2034 # read by http_code through ${!var}
$smoke && smoke_key=$(tofu_run output -raw smoke_secret_key)
container_url=$(jget app.public_endpoint <"$work/containers.json")
function_url=https://$(jget api.domain_name <"$work/functions.json")
for url in "$container_url" "$function_url"; do
  case $(http_code "$url") in
    401 | 403) ;;
    *) fail "an anonymous call to a private endpoint is not rejected" ;;
  esac
  if $smoke; then
    authorized "$url" smoke_key || fail "the smoke key cannot call a private endpoint"
  fi
done
unset smoke_key
if $smoke; then
  log "private endpoints reject anonymous calls and accept the smoke application key"
else
  log "private endpoints reject anonymous calls (authenticated call skipped: no IAM objects in least mode)"
fi

# 5. Second plan must be empty.
rc=0
tofu_run plan -no-color -detailed-exitcode >"$work/plan2.txt" 2>&1 || rc=$?
if [ "$rc" -ne 0 ]; then
  {
    sed -n '/will be\|must be/,+12p' "$work/plan2.txt"
    sed -n '/Changes to Outputs/,/^$/p' "$work/plan2.txt"
  } >"$work/diff.txt"
  safe_cat "$work/diff.txt" >&2
  fail "second plan is not empty (exit $rc)"
fi
sentinels_absent "$work/plan2.txt" || fail "a secret value appears in the second plan output"
log "second plan empty"

# 6. Destroy, then the leftover listing (also done by the exit trap).
tofu_run destroy -no-color -auto-approve >"$work/destroy.txt" 2>&1 || {
  safe_cat "$work/destroy.txt" >&2
  list_leftovers >&2
  fail "destroy"
}
destroyed=true
sentinels_absent "$work/destroy.txt" || fail "a secret value appears in destroy output"
left=$(list_leftovers) || {
  echo "$left" >&2
  fail "listing failed, leftovers unknown"
}
if [ -n "$left" ]; then
  echo "$left" >&2
  fail "leftovers prefixed $prefix"
fi
log "destroyed, no leftover prefixed $prefix"
log "PASS"
