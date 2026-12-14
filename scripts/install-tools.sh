#!/usr/bin/env bash
# Installs the exact tool versions the checks use, after checking each download against the
# SHA-256 written below. Used by CI and by anyone who wants the same versions locally.
#
#   ./scripts/install-tools.sh <folder>    e.g. ./scripts/install-tools.sh ~/.local/bin
#
# Linux on x86-64 only (the CI runners). On other systems, install the same versions by hand.
#
# Why checksums and not the tools' own GitHub Actions: see docs/adr/0003. To raise a version,
# change it here and its SHA-256, taken from the release's checksum file; see CONTRIBUTING.md.
set -euo pipefail

TERRAFORM_VERSION=1.17.3
TERRAFORM_SHA256=c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510

TFLINT_VERSION=0.66.0
TFLINT_SHA256=22be11cadc25cd02401e94c0ccc91aa63467debb8485c2a755d98f4c0a9d1e2e

TRIVY_VERSION=0.77.0
TRIVY_SHA256=c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6

TERRAFORM_DOCS_VERSION=0.25.1
TERRAFORM_DOCS_SHA256=246f1a3211c9dbbed4c4af82b856dbd40acda78816ac8cdb5203c2869b659c76

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <folder to install the tools into>" >&2
  exit 2
fi
if [[ "$(uname -s)-$(uname -m)" != "Linux-x86_64" ]]; then
  echo "error: this script only knows the Linux x86-64 downloads; install the versions it lists by hand" >&2
  exit 1
fi

dest=$1
mkdir -p "$dest"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# fetch <url> <sha256> <file name>: downloads into the work folder and stops if the hash differs.
fetch() {
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 -o "$work/$3" "$1"
  echo "$2  $work/$3" | sha256sum --check --quiet --strict
}

fetch "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
  "$TERRAFORM_SHA256" terraform.zip
unzip -q -o "$work/terraform.zip" terraform -d "$work"
install -m 0755 "$work/terraform" "$dest/terraform"

fetch "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_amd64.zip" \
  "$TFLINT_SHA256" tflint.zip
unzip -q -o "$work/tflint.zip" tflint -d "$work"
install -m 0755 "$work/tflint" "$dest/tflint"

fetch "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-64bit.tar.gz" \
  "$TRIVY_SHA256" trivy.tar.gz
tar -xzf "$work/trivy.tar.gz" -C "$work" trivy
install -m 0755 "$work/trivy" "$dest/trivy"

fetch "https://github.com/terraform-docs/terraform-docs/releases/download/v${TERRAFORM_DOCS_VERSION}/terraform-docs-v${TERRAFORM_DOCS_VERSION}-linux-amd64.tar.gz" \
  "$TERRAFORM_DOCS_SHA256" terraform-docs.tar.gz
tar -xzf "$work/terraform-docs.tar.gz" -C "$work" terraform-docs
install -m 0755 "$work/terraform-docs" "$dest/terraform-docs"

echo "Installed in $dest:"
"$dest/terraform" version | sed -n 1p
"$dest/tflint" --version | sed -n 1p
"$dest/trivy" --version | sed -n 1p
"$dest/terraform-docs" --version
