/**
 * Copyright 2024 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

locals {
  # The enforced configuration is only rendered when something is supplied for it.
  # The API does not store an empty `status`, so always rendering it produces a
  # permanent `+ status {}` diff on dry-run-only perimeters.
  enforced = (length(var.restricted_services) > 0 || length(var.resources) > 0 || length(var.access_levels) > 0 || length(var.egress_policies) > 0 || length(var.ingress_policies) > 0 || length(var.egress_policies_map) > 0 || length(var.ingress_policies_map) > 0 || !contains(var.vpc_accessible_services, "*"))
  dry_run  = (length(var.restricted_services_dry_run) > 0 || length(var.resources_dry_run) > 0 || length(var.access_levels_dry_run) > 0 || length(var.egress_policies_dry_run) > 0 || length(var.ingress_policies_dry_run) > 0 || !contains(var.vpc_accessible_services_dry_run, "*"))
}

resource "google_access_context_manager_service_perimeter" "regular_service_perimeter" {
  provider       = google
  parent         = "accessPolicies/${var.policy}"
  perimeter_type = "PERIMETER_TYPE_REGULAR"
  name           = "accessPolicies/${var.policy}/servicePerimeters/${var.perimeter_name}"
  title          = var.perimeter_name
  description    = var.description

  dynamic "status" {
    for_each = local.enforced ? ["enforced"] : []
    content {
      restricted_services = var.restricted_services
      access_levels = formatlist(
        "accessPolicies/${var.policy}/accessLevels/%s",
        var.access_levels
      )



      dynamic "vpc_accessible_services" {
        for_each = contains(var.vpc_accessible_services, "*") ? [] : [var.vpc_accessible_services]
        content {
          enable_restriction = true
          allowed_services   = vpc_accessible_services.value
        }
      }
    }
  }


  dynamic "spec" {
    for_each = local.dry_run ? ["dry-run"] : []
    content {
      restricted_services = var.restricted_services_dry_run
      access_levels = formatlist(
        "accessPolicies/${var.policy}/accessLevels/%s",
        var.access_levels_dry_run
      )



      dynamic "vpc_accessible_services" {
        for_each = contains(var.vpc_accessible_services_dry_run, "*") ? [] : [var.vpc_accessible_services_dry_run]
        content {
          enable_restriction = true
          allowed_services   = vpc_accessible_services.value
        }
      }
    }
  }
  use_explicit_dry_run_spec = local.dry_run

  lifecycle {
    ignore_changes = [
      status[0].resources,
      status[0].ingress_policies, # Allows ingress policies to be managed by google_access_context_manager_service_perimeter_ingress_policy resources
      status[0].egress_policies,  # Allows egress policies to be managed by google_access_context_manager_service_perimeter_egress_policy resources
      spec[0].resources,
      spec[0].ingress_policies, # Allows dry-run ingress policies to be managed by google_access_context_manager_service_perimeter_ingress_policy resources
      spec[0].egress_policies   # Allows dry-run egress policies to be managed by google_access_context_manager_service_perimeter_egress_policy resources
    ]
  }
}

locals {
  # enforced
  resource_keys = var.resource_keys != null ? var.resource_keys : var.resources
  resources = {
    for rk in local.resource_keys :
    rk => var.resources[index(local.resource_keys, rk)]
  }

  # dry-run
  resource_keys_dry_run = var.resource_keys_dry_run != null ? var.resource_keys_dry_run : var.resources_dry_run
  resources_dry_run = {
    for rk in local.resource_keys_dry_run :
    rk => var.resources_dry_run[index(local.resource_keys_dry_run, rk)]
  }
}

resource "google_access_context_manager_service_perimeter_resource" "service_perimeter_resource" {
  for_each       = local.resources
  perimeter_name = google_access_context_manager_service_perimeter.regular_service_perimeter.name
  resource       = can(regex("global/networks", each.value)) ? "//compute.googleapis.com/${each.value}" : "projects/${each.value}"
}

resource "google_access_context_manager_service_perimeter_dry_run_resource" "dry_run_service_perimeter_resource" {
  for_each       = local.resources_dry_run
  perimeter_name = google_access_context_manager_service_perimeter.regular_service_perimeter.name
  resource       = can(regex("global/networks", each.value)) ? "//compute.googleapis.com/${each.value}" : "projects/${each.value}"
}
