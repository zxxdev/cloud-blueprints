# 0003. Install the tools from pinned checksums, not from their actions

- **Status:** accepted
- **Date:** 2026-12-14

## Context

CI needs Terraform, TFLint, Trivy and terraform-docs. Each project offers a GitHub Action to install
or run it. An action is code that runs in the job, fetched from someone else's repository, and a
tag such as `@v1` can be moved to point at other code. That is not theoretical: on 19 March 2026
the tags of `aquasecurity/trivy-action` and `aquasecurity/setup-trivy` were force-pushed to a
malicious commit that stole the secrets of the jobs that ran it, and a malicious Trivy v0.69.4
was published ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)).

## Options

1. **The tools' own actions, pinned by commit SHA.** Little to write, and a SHA cannot be moved.
   But the action may still download the tool itself, at a version or from a place it decides,
   and each action is one more piece of someone else's code in the job.
2. **Download the release files and check each one against a SHA-256 written in the repository.**
   One short script, [scripts/install-tools.sh](../../scripts/install-tools.sh), the same in CI and
   on a developer's machine. A changed or replaced file stops the job before it runs.
3. **A container image with all the tools, pinned by digest.** Reproducible, but one more thing to
   build, scan and keep up to date.

## Decision

Option 2 for the four tools. The only actions in the workflows are GitHub's own
(`actions/checkout`, `actions/upload-artifact`, `github/codeql-action`) and this project's author's
`zxxdev/roadmap-badges`, all pinned by commit SHA.

## Consequences

- The four tools, and the providers through each module's `.terraform.lock.hcl`, are exactly
  what was reviewed: same versions, same bytes. Two known exceptions: TFLint's azurerm ruleset is
  pinned by version in `.tflint.hcl` and downloaded by `tflint --init`, which checks its
  signature, but its hash is not in the repository; and ShellCheck is the one the GitHub runner
  image brings.
- Dependabot cannot raise the tools in the script: that is done by hand, in a pull request that
  changes the version and its SHA-256 together, taken from the release's checksum file, after the
  release is at least 7 days old ([CONTRIBUTING.md](../../CONTRIBUTING.md)).
- The SHA-256 proves the file is the one the project published, not that the project was not
  compromised when it published it. Waiting 7 days before raising a version is what covers that,
  as it would have covered Trivy v0.69.4. Terraform's checksum file is also signed by HashiCorp;
  checking that signature in CI is a possible next step.
- Trivy runs with `--skip-check-update`: it uses the checks built into the pinned version, so its
  result only changes when the version does. New checks arrive with each new version.
- The script only knows Linux on x86-64. On other systems the same versions are installed by hand.
