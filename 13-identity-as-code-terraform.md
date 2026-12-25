# 13 - Identity as code with Terraform

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID.

Managed a small set of Okta and Entra objects as code with Terraform: a group, an app and one policy in each directory. I ran `plan` and `apply` from my Mac first, then moved them into GitHub Actions so a change goes through a pull request: the plan runs on the pull request, and the apply runs after merge and waits for my approval. State is kept in HCP Terraform (free tier) and never committed. I changed things in the portals on purpose to see drift detected, and I recorded every provider and permission problem I hit.

The Terraform files in `terraform/` and the workflow in `.github/workflows/terraform.yml` were written by Claude. I placed them, ran them and fixed the inputs. Claude did not run them.

The Okta org name, Entra tenant name and ID, client IDs, object IDs, tokens, secrets, admin and sign-in names, my Mac's hostname and the HCP account email are left out or blacked out. Placeholders: `<okta-org>`, `<tenant>`. Terraform plan and apply output prints real object IDs, so the screenshots of it are cropped or blacked out, and the GitHub Actions workflow replaces IDs with `<uuid>` and `<okta-id>` before they reach the public logs. All objects are made-up lab objects prefixed `TF-`. Steps 1 to 4 have no screenshots in this repo: those screens carry tenant and account names, and I did not keep clean copies.

---

## Concepts

### What Terraform is

**Terraform** is a tool that creates and changes things in other systems from text files. You write down what you want (a group, an app, a policy) in configuration files. Terraform compares that with what exists, shows you the difference, and makes the changes if you agree. It is made by HashiCorp. I had never used it before this topic, but it shows up in many identity and cloud job descriptions.

Terms used in this topic:

- **Configuration:** the `.tf` files. They describe the objects I want.
- **Provider:** the plug-in that knows how to talk to one system's API. Here: `okta/okta` and `hashicorp/azuread`.
- **State:** Terraform's record of what it created and the IDs of those objects. It is how Terraform knows that `okta_group.tf_test` in the file is group `00g...` in Okta. State can contain sensitive values, so it is never committed.
- **Plan:** a preview. Terraform refreshes its view of the real objects, compares them with the configuration, and lists what it would add, change or destroy. Nothing changes.
- **Apply:** makes the changes in the plan.
- **Drift:** the real object no longer matches the configuration, because someone changed it in the portal. `plan` shows it, and `apply` puts it back.

### Common business uses

- **Repeatability:** the same configuration builds the same objects in a test and a production tenant, or rebuilds them after a mistake.
- **Review and audit through pull requests:** a change is a proposed edit to a text file, someone reads the plan, and the git history is a record of who changed what and when.
- **Drift detection:** a scheduled or manual `plan` shows manual portal changes that nobody wrote down.
- **Speed at scale:** hundreds of similar objects from a few lines.
- **Rollback:** reverting the commit and applying puts the previous settings back (for the settings Terraform manages).

Terraform is mostly known for cloud infrastructure (servers, networks, storage). Identity teams use it too, because both Okta and Entra expose their configuration through APIs and Terraform providers exist for both.

This lab is small: 8 resources, one environment, no modules, a tiny state file. It shows the workflow and the problems. It does not show how this works at the size of a production directory.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Provider | `okta/okta` 7.1.0 | `hashicorp/azuread` 3.10.0 |
| Sign-in used locally | API token (SSWS) created by a dedicated admin user | App registration with a client secret |
| Sign-in used in GitHub Actions | Same API token, stored as a repository secret | OIDC federated credential, no secret stored in GitHub |
| What limits it | The role of the admin who created the token | The Microsoft Graph application permissions granted to the app |
| Group | `okta_group` | `azuread_group` |
| App | `okta_app_bookmark` | `azuread_application` |
| Policy | `okta_policy_password` + `okta_policy_rule_password` | `azuread_conditional_access_policy` (report-only) |

---

## Configuration

Ten steps, about 5 to 6 hours. 📸 marks a screenshot that is in this repo.

### 1. Install Terraform and set up remote state

Installed Terraform 1.17.3 on my Mac with Homebrew (`brew install hashicorp/tap/terraform`). Created a free HCP Terraform organization and a workspace named `iam-engineering-lab` (CLI-driven), set the workspace **Execution mode** to **Local**, and ran `terraform login`. With Local execution, `plan` and `apply` run on my Mac or on the GitHub runner, so the Okta and Entra credentials never go to HCP. HCP only stores the state.

The organization name (`CerealKiller`) and workspace name are in `terraform/versions.tf`. They are not secret.

### 2. Create the Okta credentials

Created a dedicated Okta user, **Terraform User**, assigned it **Super Administrator**, signed in as that user (with MFA enrolled) and created an API token named `terraform-token` under **Security > API > Tokens**. The token acts as the user that created it, so it has that user's role.

This is a lab shortcut. Super Administrator is far more than Terraform needs here. Okta recommends OAuth 2.0 for the provider; the production fix is an OAuth service app with only the scopes for the objects being managed. I did not find the smallest Okta role that works for this provider.

The token was saved to a private file with a hidden prompt, never pasted into chat or a screenshot.

### 3. Create the Entra app registration

Created the app registration **Lab-Terraform-Entra** and added these Microsoft Graph application permissions, with admin consent on this app only:

- `Application.Read.All`
- `Application.ReadWrite.OwnedBy`
- `Group.ReadWrite.All`
- `Policy.Read.All`
- `Policy.ReadWrite.ConditionalAccess`

Added a client secret (about 90 days) for runs from my Mac. I did not test whether this is the smallest working set of permissions.

The Microsoft Graph Command Line Tools enterprise app was not touched, and I did not grant admin consent on it.

### 4. Write the configuration and initialize

The configuration is in `terraform/`:

- `versions.tf`: Terraform and provider versions, and the remote state (HCP).
- `providers.tf`: two empty provider blocks. The settings come from environment variables, so no org name, tenant ID or secret is in any file.
- `okta.tf`: group `TF-Okta-Test`, bookmark app `TF-Bookmark-App` assigned to that group, password policy `TF-PW-Policy` for that group only, and rule `TF-PW-Rule`.
- `entra.tf`: group `TF-Entra-Test`, app registration `TF-Entra-Test-App`, and Conditional Access policy `TF-CA-Require-MFA-Test-Group-ReportOnly`.
- `.terraform.lock.hcl`: the provider versions and checksums. This one is committed.

The Conditional Access policy is **report-only**, applies only to the empty `TF-Entra-Test` group, and excludes the break-glass group (looked up by name as a data source, not created). It cannot lock anyone out.

Local sign-in settings live in `~/.terraform-lab.env` on my Mac, outside the repo, loaded with `source` in each terminal window. Okta uses `OKTA_ORG_NAME` (the org name only, not the URL), `OKTA_BASE_URL` and `OKTA_API_TOKEN`; Entra uses `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET` and `ARM_TENANT_ID`.

`terraform init` and `terraform validate` passed.

### 5. Plan and apply from my Mac

The first plan ended with 8 to add. 📸 ![Plan: 8 to add](images/173-terraform-plan-8-to-add.png)

Two things went wrong before it got there, and one after (see Troubleshooting). The plan hung for hours because `OKTA_ORG_NAME` held a full URL instead of the org name: 📸 ![Okta provider error: https://https://](images/174-terraform-okta-url-error.png)

The first apply created 6 of the 8 objects. The Okta password policy failed with a bare `400 Bad Request` and the rule, which depends on it, was not attempted: 📸 ![Apply: 400 Bad Request on the password policy](images/175-terraform-okta-policy-create-400.png)

I looked for the cause in the Okta System Log (search `policy.lifecycle.create`): no event was recorded, so I could not see Okta's reason. 📸 ![System Log: no policy create event](images/176-okta-system-log-no-create-event.png)

I created a policy by hand in the Okta console to see whether the console would accept it. It did, once I gave it a description (the console wants 3 to 20 characters). 📸 ![Console: description 3 to 20 characters](images/177-okta-manual-policy-description-limit.png) I deleted that manual policy afterwards.

What fixed the Terraform policy: setting `email_recovery` and `question_recovery` to `INACTIVE`. The provider defaults for both are `ACTIVE`. The two existing policies in the org (`PW-Employees` and `Default Policy`) both store all four recovery factors as inactive. After that change, `apply` created the last 2 objects, and `plan` said `No changes`. 📸 ![Plan: no changes](images/179-terraform-plan-no-changes.png)

Why this org refuses active recovery settings is not confirmed. The Okta console shows a banner on the Password page saying that password policy is evaluated alongside the enrollment policy. That is only an observation; I did not test whether it is the cause. 📸 ![Okta Password page: policies and the enrollment banner](images/178-okta-password-policies-oie-banner.png)

### 6. Check the objects in both portals

Okta: the group exists, the app is assigned to it, the password policy and its rule are active.

📸 ![Okta groups: TF-Okta-Test](images/180-okta-tf-group-created.png)

📸 ![Bookmark app assigned to the TF group](images/181-okta-tf-bookmark-assigned-to-group.png)

📸 ![TF-PW-Rule active](images/182-okta-tf-password-rule-active.png)

Entra: the group, the app registration and the Conditional Access policy exist. The policy is report-only, includes `TF-Entra-Test` and excludes the break-glass group.

📸 ![Entra group TF-Entra-Test](images/183-entra-tf-group.png)

📸 ![App registration TF-Entra-Test-App](images/184-entra-tf-app-registration.png)

📸 ![Conditional Access policy: report-only](images/185-entra-ca-policy-report-only.png)

📸 ![Policy includes TF-Entra-Test](images/186-entra-ca-policy-include-tf-group.png)

📸 ![Policy excludes the break-glass group](images/187-entra-ca-policy-exclude-breakglass.png)

### 7. Drift test

Changed two things in the portals by hand: the description of the Okta group (to "edited in portal") and the state of the Conditional Access policy (to Off). `terraform plan` found both:

📸 ![Plan: 2 to change, the drifted values](images/188-terraform-drift-plan.png)

`terraform apply` put both back (`Resources: 0 added, 2 changed, 0 destroyed`) and a new `plan` said `No changes`.

### 8. Run it from GitHub Actions

Entra sign-in uses **OIDC**: no client secret in GitHub. In the app registration I added two federated credentials: `github-apply` (for the `production` environment) and `github-plan` (for pull requests). The form asks for the GitHub organization ID and repository ID, and the subject uses GitHub's immutable format (`repo:<owner>@<owner id>/<repo>@<repo id>:...`). 📸 ![Federated credentials: github-plan and github-apply](images/189-entra-federated-credentials.png)

Repository secrets (names only): `TF_API_TOKEN`, `OKTA_API_TOKEN`, `OKTA_ORG_NAME`, `ARM_CLIENT_ID`, `ARM_TENANT_ID`. There is no `ARM_CLIENT_SECRET` in GitHub. `TF_API_TOKEN` is a separate HCP **user** token. An organization token cannot plan or apply, which I found out by opening that page first: 📸 ![HCP organization tokens page](images/190-hcp-organization-tokens-tab.png)

Created a GitHub environment named `production` with me as a required reviewer. 📸 ![production environment, required reviewer](images/191-github-production-environment-reviewer.png)

The workflow (`.github/workflows/terraform.yml`):

- On a pull request (same-repo only) that changes `terraform/**` or the workflow itself: `terraform plan`.
- On a push to `main` (the merge): `terraform apply`, which pauses until I approve the `production` environment.
- The repository is public, so the Actions logs are public. The plan and apply output is piped through `sed` to replace UUIDs with `<uuid>` and Okta-style 20-character IDs with `<okta-id>`. GitHub also masks the secret values.

The first push ran the apply job and I approved it. 📸 ![Review pending deployments](images/192-github-actions-review-deployments.png)

It failed straight away: 📸 ![Run 1: flag provided but not defined: -concise](images/193-github-actions-concise-flag-error.png)

I fixed the workflow (see Troubleshooting). The second run succeeded: Entra OIDC, the Okta token and the HCP state all worked from the runner, the apply said `No changes`, and the IDs in the log were placeholders. 📸 ![Run 2: apply, no changes, IDs replaced](images/194-github-actions-apply-no-changes.png)

`terraform init` in CI also printed a notice that Terraform changed the provider selections in the lock file. 📸 ![CI init: lock file notice](images/195-github-actions-init-lockfile-notice.png)

### 9. Make a change through a pull request

Created a branch, raised `password_min_length` on the Okta password policy from 12 to 14 (one line), pushed it and opened a pull request. The `plan` check ran on the pull request and showed exactly one change; the `apply` job was skipped, which is correct for a pull request. This was the first use of the `github-plan` credential.

📸 ![Pull request plan: password_min_length 12 -> 14](images/196-github-pr-terraform-plan.png)

📸 ![Pull request checks: plan passed, apply skipped](images/197-github-pr-checks-passed.png)

Merged the pull request. That started a run on `main` and the `apply` job waited for my approval. After approval: 📸 ![Apply: 1 changed](images/198-github-actions-apply-one-changed.png)

📸 ![Run after the merge: apply succeeded](images/199-github-actions-run-after-merge.png)

Pulled `main` and ran `terraform plan` on my Mac: `No changes`, which means the real Okta policy now holds 14.

### 10. Final checks before publishing

- Listed the tracked files and searched them for state files, `.terraform/` folders, `.env` files, `tfvars` files and credentials. None are tracked. (Three screenshot filenames from Topic 10 contain the word "credentials". They are images, not credentials.)
- Searched `terraform/` and `.github/` for the Okta org name, tenant name, my domain, my hostname, UUIDs and Okta-style IDs. No matches.
- Checked the public Actions logs of all four runs. Run 1 (the failed one, from before the ID filter existed) had four UUID-shaped values, all in GitHub runner lines (a worker ID and temporary folder names). The first 8 characters of each did not match any tenant or org ID I tracked, but that comparison is partial, so the context of each line is the real evidence.

---

## Verification

| Check | Result |
|---|---|
| First plan | 8 to add |
| First apply | 6 created; Okta password policy failed with 400; rule not attempted |
| Apply after the recovery fix | 2 added |
| Plan after that | No changes |
| Objects in the portals | All 8 found in the Okta and Entra consoles |
| Drift test | Plan showed 2 changes (group description, Conditional Access state); apply reverted both; plan then showed no changes |
| GitHub Actions run 1 | Failed: `-concise` flag |
| GitHub Actions run 2 | Succeeded; apply with no changes; IDs shown as placeholders |
| Pull request plan | 0 to add, 1 to change, 0 to destroy (`password_min_length` 12 to 14) |
| Apply after merge and approval | 0 added, 1 changed, 0 destroyed |
| Local plan after the pull | No changes |

### What the evidence shows

- **Plan vs real state:** `plan` refreshes the real objects before comparing, so it caught the portal edits. It did not catch the Okta 400 on create: a plan does not send the create request, so a plan that passes does not prove the apply will.
- **Pull request flow:** the change did not reach Okta until after merge and my approval.
- **No secrets in GitHub for Entra:** the apply authenticated with OIDC.

### Not tested

- Whether a plan on a pull request from a fork is safe. The workflow only runs the plan for pull requests from the same repository.
- A saved plan carried from the pull request to the apply. The apply makes its own fresh plan, so what runs after merge can differ from what was reviewed if something drifts in between.
- `terraform destroy` and cleanup (deferred to the end of the whole lab).

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Homebrew install of Terraform failed with "Command Line Tools too outdated" | The Mac's Command Line Tools were older than Homebrew wanted | Updated the Command Line Tools and ran the install again |
| `terraform plan` hung after the data sources were read, then failed on the Okta provider with `Get "https://https://api/v1/users/me": context canceled` | `OKTA_ORG_NAME` held the full `https://...okta.com` URL (35 characters) and not the org name. The provider builds the address from the org name, so the URL got doubled, and it kept retrying. I confirmed this by checking the variable's length and first characters. Why the URL ended up in the file is unknown. | Edited the line in `~/.terraform-lab.env` so it holds only the org name (18 characters, starts with `integrator-`) |
| `~/.terraform-lab.env` had a duplicate `OKTA_API_TOKEN` line (7 lines, expected 6) | Unknown | Removed the duplicate and counted the lines again |
| Terraform User's Okta username had to be on the tenant's own domain | The Add person form refused other domains. I did not screenshot the error and did not find which setting enforces it. | Used the tenant domain. Recorded as my observation only. |
| Entra permission `Policy.Read.ConditionalAccess` was not enough | Creating and changing a Conditional Access policy needs write access | Used `Policy.ReadWrite.ConditionalAccess` and consented on this app only |
| `okta_policy_password` create returned a bare `400 Bad Request` with no reason | The provider does not show Okta's message and there was no System Log event. With `email_recovery` and `question_recovery` at the provider default (`ACTIVE`), Okta rejected the create. Setting both to `INACTIVE` was the only change between the failing and working runs. Why this org rejects ACTIVE is not confirmed. | Set both to `INACTIVE` in `okta.tf` |
| My first guess was that the 51-character policy description caused the 400 | Wrong. The console form limits descriptions to 3 to 20 characters, but a 13-character description in Terraform still failed. | Dropped the theory. The final file has the short description `TF lab policy`. I never retested the original long description with recovery set to `INACTIVE`. |
| The Entra provider printed a warning at plan time about an invalid plan for `conditional_access_policy` (an unknown value under `included_groups`) | Not investigated. The provider said it was tolerating it. | None. No effect seen; the plan and apply worked. |
| Entra federated credential form asked for an Organization ID and Repository ID | The form requires GitHub's numeric IDs, and the subject uses the immutable format with them | Read both from the GitHub API with `gh api` and entered them |
| Environment name typed as `Production` | The subject is case-sensitive and the workflow environment is `production` | Retyped it in lowercase |
| HCP token page showed Organization tokens | An organization token cannot plan or apply | Created a user token on the User tokens tab |
| GitHub Actions run 1 failed with `flag provided but not defined: -concise` | I had assumed `terraform plan` and `apply` had a `-concise` flag. This Terraform version does not. | Rewrote the step to filter the output with `sed` instead (IDs replaced with placeholders) and added the workflow file to the trigger paths |
| CI `terraform init` said Terraform changed the provider selections in `.terraform.lock.hcl` | Most likely the runner added checksums for Linux, because the file in the repo was created on a Mac. Not confirmed. | Left as is. It is harmless. The usual fix is `terraform providers lock` for both platforms. |
| Yellow Actions warning: Node.js 20 is deprecated for the actions used | GitHub is forcing the actions onto Node 24 | None. A later tidy-up is moving to newer action versions. |

---

## Skipped, not tested, or unresolved

- **Okta API token with Super Administrator.** A lab shortcut. In production it should be an OAuth service app with narrow scopes. I did not find the smallest Okta role that works.
- **The Entra permission list.** Not tested as the minimum.
- **Okta has no OIDC sign-in for GitHub Actions.** The Okta token is a static secret stored in GitHub. Entra does not need one.
- **Why this Okta org rejects active password-recovery settings.** Unconfirmed (see Step 5).
- **Which Okta setting forces the tenant's domain on usernames.** Not found.
- **Why the full URL was in `OKTA_ORG_NAME`, and why `OKTA_API_TOKEN` was duplicated.** Unknown.
- **Entra "invalid plan" warning at plan time.** Not investigated.
- **Lock file checksums for Linux.** Cause unconfirmed; not changed.
- **`github-plan` credential subject.** I only saw it truncated in the portal. It worked, because the pull request plan authenticated to Entra.
- **Hardening that a real setup would add:** pin the GitHub actions to commit SHAs, use a team token and not a personal user token for HCP, apply the saved plan from the pull request, and require a pull request on `main` with branch protection.
- **Okta `terraform destroy` and the cleanup of the credentials.** Deferred to the end of the lab.

---

## Takeaways

- Terraform is a preview-then-apply loop over an API. `plan` is the useful part: it showed my own portal edits as a diff.
- A plan that passes does not prove the apply will. The Okta create failed after a clean plan, and the provider hid the reason, so I had to find the cause by changing one thing at a time.
- Keep sign-in settings out of the files: both provider blocks are empty and everything comes from environment variables or secrets.
- OIDC removes the stored secret for Entra, but not for Okta.
- On a public repository, plan and apply logs are public. Filtering IDs out before the output reaches the log is worth doing, and checking the old runs is part of finishing.
- Review happens in the pull request: the plan is attached to it, and nothing reaches the directory until merge and approval.
