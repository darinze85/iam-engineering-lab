# Okta objects managed as code. Everything is prefixed TF- so it is easy to
# tell apart from the objects built by hand in Topics 1-10.

# A group.
resource "okta_group" "tf_test" {
  name        = "TF-Okta-Test"
  description = "Managed by Terraform (iam-engineering-lab Topic 13)"
}

# A bookmark app (a dashboard tile that opens a URL, no SSO).
resource "okta_app_bookmark" "tf_test" {
  label = "TF-Bookmark-App"
  url   = "https://example.com"
}

# Assign the group to the app, as a separate resource.
resource "okta_app_group_assignment" "tf_test" {
  app_id   = okta_app_bookmark.tf_test.id
  group_id = okta_group.tf_test.id
}

# One policy: a password policy that applies only to the TF test group.
# The group is empty, so no real user is affected.
resource "okta_policy_password" "tf_test" {
  name                   = "TF-PW-Policy"
  status                 = "ACTIVE"
  description            = "TF lab policy"
  email_recovery    = "INACTIVE"
  question_recovery = "INACTIVE"
  groups_included        = [okta_group.tf_test.id]
  password_min_length    = 12
  password_history_count = 4
}

# A policy needs a rule to take effect.
resource "okta_policy_rule_password" "tf_test" {
  policy_id = okta_policy_password.tf_test.id
  name      = "TF-PW-Rule"
  status    = "ACTIVE"
}
