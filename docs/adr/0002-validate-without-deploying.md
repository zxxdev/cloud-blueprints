# 0002. Validate the blueprints without deploying them

- **Status:** accepted
- **Date:** 2026-12-14

## Context

Infrastructure that stays deployed costs money every hour, used or not: a VPN gateway, a managed
firewall or a database that is always on. This is a personal project, so nothing can be left
running. Yet the blueprints must still be checked, on every change, by something better than
reading them. In a company the same is true before anything is applied: code is reviewed,
validated and tested, and only then deployed.

## Options

1. **Deploy every change to a real subscription from CI, then destroy it.** The strongest proof
   that Azure accepts the code. It needs cloud credentials in CI, costs money on every run, takes
   minutes to hours, and a failed destroy leaves resources billing.
2. **Deploy once by hand, keep the evidence, and destroy it.** Real proof for one moment, at a
   cost of cents if it is done within the hour. It proves nothing about later changes.
3. **Never deploy; check statically and with mocked providers.** Every change is checked, for
   free, with no account and no credentials.

## Decision

Option 3. CI runs, on every change and with no cloud account:

| Check | What it proves |
| --- | --- |
| `terraform fmt` and `terraform validate` | The code is formatted and correct for the provider's schema. |
| TFLint, with the azurerm ruleset | It follows the language's conventions; no invalid SKUs or sizes. |
| Trivy | No known insecure configuration, and no secret in the files. |
| `terraform test` with mocked providers | The blueprint's logic: names, tags, allowed values, and later address ranges, peerings and public access. |

The job has no cloud credentials and no permission to ask for one; its first step fails if any
shows up. Option 2 stays possible, if ever chosen: it would be recorded in the README with its
date and evidence.

## Consequences

- Every change is checked quickly, at no cost and with no secret to leak.
- What stays untested, and must be said whenever this project is presented:
  - whether Azure accepts the request: a name already taken, a quota, a SKU not offered in a
    region, a policy that denies it;
  - real behaviour: routing, DNS resolution, whether a private endpoint is reachable;
  - provider bugs and API changes, since the mock only knows the provider's schema.
- A mock returns what the test tells it to. A test that asserts a value the mock was given proves
  only the wiring (`apply_returns_the_id_from_the_provider` does that, on purpose); the test of a
  rule asserts what the module computes.
- If a blueprint ever needs real proof, option 2 is the next step.
