#!/usr/bin/env bash
# Runs the repository's checks: the same commands locally and in CI. Nothing here talks to a
# cloud: no credentials are needed, and none must be present (see the `no-credentials` step).
#
#   ./scripts/check.sh               all the checks, in the order CI runs them
#   ./scripts/check.sh <step>...     only those steps
#
# Steps:
#   no-credentials  fails if a cloud credential is in the environment
#   shell           ShellCheck on the scripts (skipped with a notice if ShellCheck is missing)
#   fmt             terraform fmt, check only (fmt-fix rewrites the files)
#   validate        terraform init without a backend, then terraform validate, in every root
#   lint            TFLint with the terraform and azurerm rulesets
#   security        Trivy: misconfigurations and secrets; any finding fails
#   docs            module and blueprint READMEs match terraform-docs (docs-fix rewrites them)
#   test            terraform test with mocked providers; JUnit reports in reports/
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo"

# Providers are large (azurerm is over 100 MB): download each version once, not once per folder.
export TF_PLUGIN_CACHE_DIR=${TF_PLUGIN_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/terraform-plugins}
export TF_IN_AUTOMATION=1
export CHECKPOINT_DISABLE=1 # no version check calls to HashiCorp
mkdir -p "$TF_PLUGIN_CACHE_DIR"

step() { printf '\n== %s\n' "$*"; }

# Every folder with Terraform files under modules/ and blueprints/ is checked on its own. The
# list is read into an array, not piped into a loop, so a failed find stops the script, and an
# empty list is an error: a check that found nothing to check must not pass.
roots=()
documented=()
list_roots() {
  local found_roots found_modules found_blueprints="" found_documented
  local -a tops=(modules)
  if [[ ! -d modules ]]; then
    echo "error: modules/ does not exist" >&2
    exit 1
  fi
  if [[ -d blueprints ]]; then tops+=(blueprints); fi
  # An assignment from $( ) keeps the exit status, so with pipefail a failed find stops here.
  found_roots=$(find "${tops[@]}" -name '*.tf' -not -path '*/.terraform/*' -exec dirname {} \; | sort -u)
  found_modules=$(find modules -mindepth 1 -maxdepth 1 -type d | sort)
  if [[ -z "$found_roots" || -z "$found_modules" ]]; then
    echo "error: no Terraform folder found under modules/ or blueprints/" >&2
    exit 1
  fi
  mapfile -t roots <<< "$found_roots"
  # Each module and each blueprint has a README with its inputs and outputs.
  if [[ -d blueprints ]]; then
    found_blueprints=$(find blueprints -mindepth 1 -maxdepth 1 -type d | sort)
  fi
  found_documented=$(printf '%s\n' "$found_modules" "$found_blueprints" | sed '/^$/d')
  mapfile -t documented <<< "$found_documented"
}

check_no_credentials() {
  step "No cloud credentials in the environment"
  # Credentials the azurerm, aws and google providers would pick up, and the variable that lets a
  # GitHub Actions job ask for an OIDC token (present only when the job may sign in to a cloud).
  local names=(
    ARM_CLIENT_ID ARM_CLIENT_SECRET ARM_CLIENT_CERTIFICATE_PATH ARM_CLIENT_CERTIFICATE_PASSWORD
    ARM_OIDC_TOKEN ARM_OIDC_TOKEN_FILE_PATH ARM_OIDC_REQUEST_TOKEN ARM_USE_OIDC ARM_USE_MSI
    ARM_USE_CLI ARM_SUBSCRIPTION_ID ARM_TENANT_ID ARM_ACCESS_KEY ARM_SAS_TOKEN
    AZURE_CLIENT_ID AZURE_CLIENT_SECRET AZURE_TENANT_ID AZURE_SUBSCRIPTION_ID
    AZURE_FEDERATED_TOKEN_FILE
    AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE AWS_ROLE_ARN
    AWS_WEB_IDENTITY_TOKEN_FILE
    GOOGLE_APPLICATION_CREDENTIALS GOOGLE_CREDENTIALS GOOGLE_OAUTH_ACCESS_TOKEN
    ACTIONS_ID_TOKEN_REQUEST_URL ACTIONS_ID_TOKEN_REQUEST_TOKEN
  )
  local found=()
  for name in "${names[@]}"; do
    if [[ -n "${!name:-}" ]]; then found+=("$name"); fi
  done
  if ((${#found[@]})); then
    echo "error: these must not be set, the checks run without any cloud account: ${found[*]}" >&2
    return 1
  fi
  echo "None of the ${#names[@]} credential variables is set."
}

check_shell() {
  step "ShellCheck"
  if ! command -v shellcheck > /dev/null; then
    # In CI it must run: GitHub's Ubuntu runners include it, and if one stops doing so, the step
    # has to fail rather than pass without checking anything.
    if [[ "${CI:-}" == "true" ]]; then
      echo "error: shellcheck is not installed" >&2
      return 1
    fi
    echo "notice: shellcheck is not installed, skipping (CI runs it)"
    return 0
  fi
  shellcheck --version | sed -n 2p
  shellcheck scripts/*.sh
  echo "No findings."
}

check_fmt() {
  step "terraform fmt"
  terraform fmt -check -recursive -diff
  echo "Formatted."
}

fix_fmt() { terraform fmt -recursive; }

check_validate() {
  local dir
  for dir in "${roots[@]}"; do
    step "terraform validate: $dir"
    # -lockfile=readonly: use exactly the providers and hashes in .terraform.lock.hcl.
    terraform -chdir="$dir" init -backend=false -input=false -lockfile=readonly > /dev/null
    terraform -chdir="$dir" validate
  done
}

check_lint() {
  step "TFLint"
  tflint --init --config "$repo/.tflint.hcl"
  tflint --recursive --config "$repo/.tflint.hcl" --format compact
  echo "No findings."
}

check_security() {
  step "Trivy"
  # --skip-check-update: use the checks built into this Trivy version, so the result only
  # changes when the pinned version does. Every severity fails; an accepted finding goes in
  # .trivyignore.yaml, with the reason, which Trivy only reads when it is named.
  local ignore=()
  if [[ -f .trivyignore.yaml ]]; then ignore=(--ignorefile .trivyignore.yaml); fi
  trivy fs --scanners misconfig,secret --exit-code 1 "${ignore[@]}" \
    --skip-dirs '**/.terraform' --skip-dirs reports --skip-dirs roadmap-badges \
    --skip-check-update --skip-version-check --disable-telemetry --quiet .
  echo "No findings."
}

check_docs() {
  local dir
  for dir in "${documented[@]}"; do
    step "terraform-docs: $dir"
    terraform-docs --config "$repo/.terraform-docs.yml" --output-check "$dir"
  done
}

fix_docs() {
  local dir
  for dir in "${documented[@]}"; do
    terraform-docs --config "$repo/.terraform-docs.yml" "$dir"
  done
}

check_test() {
  local dir name
  mkdir -p reports
  for dir in "${roots[@]}"; do
    if ! compgen -G "$dir/tests/*.tftest.hcl" > /dev/null; then
      # Every module must have tests; a blueprint may only put tested modules together.
      if [[ "$dir" == modules/* ]]; then
        echo "error: $dir has no tests in $dir/tests/*.tftest.hcl" >&2
        return 1
      fi
      continue
    fi
    name=$(echo "$dir" | tr '/' '-')
    step "terraform test: $dir"
    terraform -chdir="$dir" init -backend=false -input=false -lockfile=readonly > /dev/null
    terraform -chdir="$dir" test -junit-xml="$repo/reports/$name.xml"
  done
}

all=(no-credentials shell fmt validate lint security docs test)
steps=("$@")
((${#steps[@]})) || steps=("${all[@]}")
list_roots

for s in "${steps[@]}"; do
  case "$s" in
    no-credentials) check_no_credentials ;;
    shell) check_shell ;;
    fmt) check_fmt ;;
    fmt-fix) fix_fmt ;;
    validate) check_validate ;;
    lint) check_lint ;;
    security) check_security ;;
    docs) check_docs ;;
    docs-fix) fix_docs ;;
    test) check_test ;;
    *)
      echo "error: unknown step '$s' (steps: ${all[*]} fmt-fix docs-fix)" >&2
      exit 2
      ;;
  esac
done
