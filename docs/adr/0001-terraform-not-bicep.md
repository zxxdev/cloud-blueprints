# 0001. Write the blueprints in Terraform, not Bicep

- **Status:** accepted
- **Date:** 2026-12-14

## Context

The blueprints are mostly for Azure, with one equivalent on AWS. They have to be checked in CI
with no cloud account (see [0002](0002-validate-without-deploying.md)): the language must allow
testing a blueprint's logic, such as the name it builds or whether two address ranges overlap,
without talking to a cloud.

## Options

1. **Bicep.** Microsoft's language for Azure Resource Manager. No state file to look after (Azure
   is the state), new Azure features on day one, and it is what many Azure teams use. But it is
   Azure only, so the AWS blueprint would need a second language. Without Azure, the linter and
   `bicep build` find mistakes, but the useful preview (`what-if`) needs a signed-in subscription.
2. **Terraform.** One language for Azure, AWS and almost anything with an API. `terraform test`
   can replace a provider with a mock (`mock_provider`), so a plan, and even an apply, runs with
   made-up values and no credentials. It keeps a state file, which in a team must be stored
   remotely with locking. Since version 1.6 (2023) it is under the Business Source License, which
   allows this use but is no longer open source.
3. **OpenTofu.** The open-source fork of Terraform (MPL 2.0, Linux Foundation), with the same
   language and its own test command with mocks. Smaller ecosystem, and fewer job offers ask for
   it by name.

## Decision

Terraform, with `terraform test` and mocked providers for the logic.

## Consequences

- One language and one set of tools (TFLint, Trivy, terraform-docs) for both clouds.
- The tests run in CI quickly and without credentials.
- Mocks prove the blueprint's logic, not that Azure accepts it (see
  [0002](0002-validate-without-deploying.md)).
- A state file would have to be managed if a blueprint were ever applied: remote, locked, and
  treated as a secret, since it can hold sensitive values.
- New Azure features can reach the `azurerm` provider later than Bicep.
- The code would probably run on OpenTofu with few or no changes, but only Terraform is tested.
  If the licence ever stopped allowing this use, OpenTofu is the way out.
