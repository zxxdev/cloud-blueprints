# Tests for the resource-group module, against a mocked azurerm provider: Terraform plans and
# applies with made-up values, without an Azure account or credentials, and nothing is created.
# They prove the module's logic (name, tags, allowed values), not that Azure would accept it.

mock_provider "azurerm" {
  # Without a default, the mock returns a random string as the ID.
  mock_resource "azurerm_resource_group" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-shop-prod-weu"
    }
  }
}

variables {
  workload    = "shop"
  environment = "prod"
  location    = "westeurope"
  owner       = "platform-team"
}

run "name_follows_the_convention" {
  command = plan

  assert {
    condition     = azurerm_resource_group.this.name == "rg-shop-prod-weu"
    error_message = "Expected rg-shop-prod-weu, got ${azurerm_resource_group.this.name}."
  }

  assert {
    condition     = output.name_suffix == "shop-prod-weu"
    error_message = "The suffix for the other resources should be the name without rg-, got ${output.name_suffix}."
  }
}

run "region_code_comes_from_the_location" {
  command = plan

  variables {
    environment = "dev"
    location    = "swedencentral"
  }

  assert {
    condition     = azurerm_resource_group.this.name == "rg-shop-dev-sdc"
    error_message = "Expected rg-shop-dev-sdc, got ${azurerm_resource_group.this.name}."
  }
}

run "every_allowed_region_has_its_code" {
  # The whole list, so a typo in a code or a region added by mistake breaks a test.
  command = plan

  assert {
    # Both sides are objects: a map on the right would never be equal, whatever it held.
    condition = local.region_codes == {
      francecentral      = "frc"
      germanywestcentral = "gwc"
      northeurope        = "neu"
      spaincentral       = "spc"
      swedencentral      = "sdc"
      westeurope         = "weu"
    }
    error_message = "The allowed regions or their codes changed: update this test only on purpose."
  }
}

run "required_tags_are_set" {
  command = plan

  assert {
    condition = azurerm_resource_group.this.tags == tomap({
      workload    = "shop"
      environment = "prod"
      owner       = "platform-team"
      managed-by  = "terraform"
    })
    error_message = "The resource group must carry exactly the four required tags."
  }
}

run "extra_tags_are_kept" {
  command = plan

  variables {
    tags = { cost-center = "cc-1234" }
  }

  assert {
    condition     = azurerm_resource_group.this.tags["cost-center"] == "cc-1234" && length(azurerm_resource_group.this.tags) == 5
    error_message = "The extra tag must be added to the four required ones."
  }
}

run "required_tag_cannot_be_overridden" {
  command = plan

  variables {
    tags = { owner = "someone-else" }
  }

  expect_failures = [var.tags]
}

run "managed_by_tag_cannot_be_overridden" {
  command = plan

  variables {
    tags = { managed-by = "portal" }
  }

  expect_failures = [var.tags]
}

run "region_outside_europe_is_rejected" {
  command = plan

  variables {
    location = "eastus"
  }

  expect_failures = [var.location]
}

run "european_region_not_in_the_list_is_rejected" {
  # The list is an allow-list, not "anything in Europe".
  command = plan

  variables {
    location = "uksouth"
  }

  expect_failures = [var.location]
}

run "owner_with_spaces_is_rejected" {
  command = plan

  variables {
    owner = "Platform Team"
  }

  expect_failures = [var.owner]
}

run "workload_too_short_is_rejected" {
  command = plan

  variables {
    workload = "s"
  }

  expect_failures = [var.workload]
}

run "unknown_environment_is_rejected" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

run "workload_with_capitals_is_rejected" {
  command = plan

  variables {
    workload = "Shop"
  }

  expect_failures = [var.workload]
}

run "apply_returns_the_id_from_the_provider" {
  # A full apply against the mock: the outputs are what the provider returned.
  command = apply

  assert {
    condition     = output.id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-shop-prod-weu"
    error_message = "The id output must be the ID the provider returned."
  }

  assert {
    condition     = output.location == "westeurope" && output.name == "rg-shop-prod-weu"
    error_message = "The name and location outputs must match the resource group."
  }
}
