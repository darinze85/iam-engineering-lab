# Both provider blocks are empty on purpose. No org name, tenant ID or secret
# is written in code. Each provider reads its settings from environment variables:
#
#   Okta:    OKTA_ORG_NAME, OKTA_BASE_URL, OKTA_API_TOKEN
#   Entra:   ARM_TENANT_ID, ARM_CLIENT_ID, ARM_CLIENT_SECRET   (local runs)
#            ARM_USE_OIDC=true plus the GitHub Actions token     (Actions runs)
#
# Locally these come from ~/.terraform-lab.env (outside the repo).
# In GitHub Actions they come from repository secrets.

provider "okta" {}

provider "azuread" {}
