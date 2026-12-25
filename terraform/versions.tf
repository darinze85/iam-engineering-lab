# Topic 13: identity as code. Terraform and provider versions, and where state lives.
#
# State is stored in HCP Terraform (free tier). The workspace is set to Local
# execution, so plan and apply run on this Mac or in GitHub Actions and the
# Okta and Entra credentials never leave them. HCP only stores the state file.

terraform {
  required_version = ">= 1.9"

  required_providers {
    okta = {
      source  = "okta/okta"
      version = "~> 7.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.10"
    }
  }

  cloud {
    organization = "CerealKiller"

    workspaces {
      name = "iam-engineering-lab"
    }
  }
}
