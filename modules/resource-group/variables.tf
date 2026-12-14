variable "workload" {
  description = "Short name of what the resource group holds, such as `shop` or `hub`: 2 to 16 lowercase letters or digits, starting with a letter. Used in the name and in the `workload` tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,15}$", var.workload))
    error_message = "workload must be 2 to 16 lowercase letters or digits, starting with a letter (for example \"shop\")."
  }
}

variable "environment" {
  description = "Environment the resources belong to: `dev`, `test` or `prod`. Used in the name and in the `environment` tag."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be dev, test or prod."
  }
}

variable "location" {
  description = "Azure region for the resource group. Only the European regions listed in `local.region_codes` are allowed."
  type        = string
  nullable    = false

  validation {
    condition     = contains(keys(local.region_codes), var.location)
    error_message = "location must be one of the allowed European regions: ${join(", ", sort(keys(local.region_codes)))}."
  }
}

variable "owner" {
  description = "Team accountable for the resources, such as `platform-team`. Goes in the `owner` tag."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,62}$", var.owner))
    error_message = "owner must be a team name: 2 to 63 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "tags" {
  description = "Extra tags, such as `cost-center`. They cannot set the tags the module sets itself: `workload`, `environment`, `owner` and `managed-by`."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setintersection(keys(var.tags), ["workload", "environment", "owner", "managed-by"])) == 0
    error_message = "tags cannot set workload, environment, owner or managed-by: the module sets them from its inputs."
  }
}
