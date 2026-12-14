# TFLint configuration, used for every folder by ./scripts/check.sh lint.
config {
  call_module_type = "local"
}

# Built into TFLint: Terraform language rules. "all" adds the style rules (naming, documented
# variables and outputs, standard file layout) to the recommended ones.
plugin "terraform" {
  enabled = true
  preset  = "all"
}

# Azure rules: invalid SKUs, sizes and names that terraform validate cannot see.
plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}
