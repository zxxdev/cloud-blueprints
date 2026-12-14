# Security policy

## Reporting a vulnerability

Please **do not open a public issue**. Use GitHub's private reporting instead:
[Report a vulnerability](https://github.com/zxxdev/cloud-blueprints/security/advisories/new).

Include the module or blueprint involved, what an attacker could do if it were deployed, and how
to see it. I will acknowledge the report within a week and keep you updated until it is fixed.

## Scope

Nothing here is deployed, and CI never signs in to a cloud. The risk is in what someone would get
if they applied a blueprint, or in the tools that check it. Reports about any of these are
welcome:

- a module or blueprint that exposes something to the internet, grants more access than it needs
  or turns off a protection, without saying so;
- a way to put a secret in the code, the variables or the state without the checks noticing;
- a check that passes when it should fail;
- a tool, provider or action that is not the one pinned in the repository.

## Using the blueprints

If you apply a blueprint, you do it in your own subscription and at your own cost. Review the plan
first, keep the state in a remote backend with locking and restricted access (it can hold
sensitive values), and give Terraform an identity with only the permissions it needs.
