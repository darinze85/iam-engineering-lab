# Entra objects managed as code. Everything is prefixed TF-.

# The identity Terraform runs as. With the Application.ReadWrite.OwnedBy
# permission, Terraform can only manage apps it owns, so it must be listed as owner.
data "azuread_client_config" "current" {}

# The existing break-glass group, looked up by name (not created here).
# It is excluded from the Conditional Access policy below.
data "azuread_group" "breakglass" {
  display_name = "UG-breakglass"
}

# A security group.
resource "azuread_group" "tf_test" {
  display_name     = "TF-Entra-Test"
  description      = "Managed by Terraform (iam-engineering-lab Topic 13)"
  security_enabled = true
  owners           = [data.azuread_client_config.current.object_id]
}

# An app registration.
resource "azuread_application" "tf_test" {
  display_name     = "TF-Entra-Test-App"
  sign_in_audience = "AzureADMyOrg"
  owners           = [data.azuread_client_config.current.object_id]
}

# One policy: Conditional Access in REPORT-ONLY mode. It targets only the TF test
# group (empty, so it affects nobody) and excludes the break-glass group.
resource "azuread_conditional_access_policy" "tf_test" {
  display_name = "TF-CA-Require-MFA-Test-Group-ReportOnly"
  state        = "enabledForReportingButNotEnforced"

  conditions {
    client_app_types = ["all"]

    applications {
      included_applications = ["All"]
    }

    users {
      included_groups = [azuread_group.tf_test.object_id]
      excluded_groups = [data.azuread_group.breakglass.object_id]
    }
  }

  grant_controls {
    operator          = "OR"
    built_in_controls = ["mfa"]
  }
}
