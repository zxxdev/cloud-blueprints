# Contributing

Bug reports and suggestions are very welcome: please
[open an issue](https://github.com/zxxdev/cloud-blueprints/issues/new/choose).
For security problems, follow [SECURITY.md](SECURITY.md) instead.

## How changes are made

Every change follows the same path, including my own:

1. An issue describes the change and its acceptance criteria.
2. Work happens on a branch named `<type>/<issue>-<summary>`, for example `feat/4-hub-spoke`.
3. Commits follow [Conventional Commits](https://www.conventionalcommits.org/):
   `feat`, `fix`, `docs`, `refactor`, `test`, `build`, `ci`, `chore`.
4. A pull request closes the issue. CI must be green before it is merged.
5. Pull requests are rebase-merged, so every commit of the branch lands on `main`: each one must
   make sense on its own.

## Running the checks

Requirements: Linux on x86-64 for the install script (on other systems, install the versions it
lists by hand), `curl`, `unzip` and Bash. ShellCheck is optional locally; CI runs it. No cloud
account is needed, and none should be signed in.

```bash
./scripts/install-tools.sh ~/.local/bin   # Terraform, TFLint, Trivy, terraform-docs, pinned
./scripts/check.sh                        # every check, in the order CI runs them
./scripts/check.sh test                   # one step: no-credentials, shell, fmt, validate,
                                          # lint, security, docs or test
./scripts/check.sh fmt-fix docs-fix       # rewrite the formatting and the module READMEs
```

Test reports (JUnit) are written to `reports/`, which Git ignores.

## Adding a module

A module is a folder in `modules/` with `main.tf`, `variables.tf`, `outputs.tf` and `versions.tf`
(TFLint checks the layout), a `README.md` with the `BEGIN_TF_DOCS` and `END_TF_DOCS` markers, and
its tests in `tests/<module_name>.tftest.hcl`. The test file takes the module's name because the
reports identify a test by its file name and its `run` block, so two modules must not share a
file name.

- Every variable and output has a description; every variable has a type and, where it can be
  wrong, a validation with an error message that says what is allowed.
- Tests run against `mock_provider`, never a real provider. A test of a rule asserts what the
  module computes, not a value the mock was given.
- Create its lock file with the provider hashes of every platform, from the module's folder:

  ```bash
  terraform init -backend=false
  terraform providers lock -platform=linux_amd64 -platform=linux_arm64 \
    -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64
  ```

  CI runs `terraform init -lockfile=readonly`, so a provider that does not match the lock file
  fails instead of being downloaded.

## Linking a test to what it proves

[progress.yml](progress.yml) lists the design rules and the blueprints, and CI turns the test
reports into a progress figure with [roadmap-badges](https://github.com/zxxdev/roadmap-badges).
A `run` block's name cannot hold a tag, so an item lists its tests by `name` (the `run` block)
and `classname` (the test file, as `tests/<file>.tftest.hcl`). An item is done only when all its
tests pass. Never remove an item to raise the figure: give it `dropped:` and the reason instead.

## Raising a version

- **Providers and actions:** Dependabot opens the pull requests, 7 days after each release.
- **Terraform, TFLint, Trivy and terraform-docs** are pinned in
  [scripts/install-tools.sh](scripts/install-tools.sh), which Dependabot cannot read. Raise the
  version and its SHA-256 together, copied from the checksum file of the release on the
  project's own site or GitHub releases, and only once the release is at least 7 days old. Say in
  the pull request where the checksum came from. Why: [ADR 0003](docs/adr/0003-tools-pinned-by-checksum.md).
- **TFLint's azurerm ruleset** is pinned in [.tflint.hcl](.tflint.hcl), with the same rule.
