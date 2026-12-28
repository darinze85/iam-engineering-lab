# IAM engineering lab (Okta + Entra)

A hands-on identity and access management lab built on two identity providers: **Okta** and **Microsoft Entra ID**. Twelve topics, each a core IAM engineering concept, built from real configuration, with the same write-up structure as my [`entra-identity-lab`](../entra-identity-lab), `intune-endpoint-lab`, and the Purview and Defender labs.

Each topic file follows the same structure: Concepts, Configuration, Verification, Troubleshooting, Takeaways. Troubleshooting records what broke, not only the happy path. Anything skipped or not verified is written down as such.

Everything here is lab scale: made-up users, made-up data and test applications only.

## Status

| # | Topic | IdP | Status |
|---|---|---|---|
| 1 | [Okta org, admin roles and directory](01-okta-org-admin-roles-directory.md) | Okta | ✅ |
| 2 | [Authentication policies and MFA](02-authentication-policies-and-mfa.md) | Okta (Entra for comparison) | ✅ |
| 3 | [SAML SSO with Okta as IdP](03-saml-sso-with-okta.md) | Okta | ✅ |
| 4 | [OAuth 2.0 and OIDC](04-oauth-2-and-oidc.md) | Okta + Entra | ✅ |
| 5 | [Federation between Okta and Entra](05-federation-okta-entra.md) | Okta + Entra | ✅ |
| 6 | [SCIM provisioning](06-scim-provisioning.md) | Okta + Entra | ✅ |
| 7 | [Joiner, mover and leaver automation](07-joiner-mover-leaver.md) | Okta + Entra | ✅ |
| 8 | [RBAC and group-based access](08-rbac-and-group-based-access.md) | Okta + Entra | ✅ |
| 9 | [Privileged access](09-privileged-access.md) | Okta (Entra PIM is in the [Entra lab](https://github.com/darinze85/entra-identity-lab/blob/main/03-privileged-identity-management.md)) | ✅ |
| 10 | [Non-human identities](10-non-human-identities.md) | Okta + Entra | ✅ |
| 11 | [Identity as code with Terraform](11-identity-as-code-terraform.md) | Okta + Entra | ✅ |
| 12 | [API automation and access reporting](12-api-automation-access-reporting.md) | Okta + Entra | ✅ |

## Covered in the Entra identity lab

These are not repeated here. Topics in this lab build on them.

| Entra lab topic | Status |
|---|---|
| Authentication methods | Done |
| External identities / B2B guest | Done |
| PIM | Done |
| Cloudflare Access with OIDC SSO | Done |
| SAML SSO (Entra as IdP) | Done |
| Identity Protection | Done |
| Identity governance (access reviews, entitlement management) | Done |

## Environment

| Item | Details |
|---|---|
| Okta | Integrator Free Plan org (`<okta-org>`), 10 active users maximum |
| Entra | Personal Microsoft 365 tenant (`<tenant>`), custom domain, Microsoft 365 E5 trial |
| Admin accounts | Okta: super admin plus a second super admin as break-glass. Entra: lab admin plus a break-glass account |
| Test users | Made-up users in Okta; one standard test user in Entra |
| Devices | A Windows 11 VM for anything risky, an iPhone with Okta Verify for MFA tests |
| Admin workstation | MacBook (zsh, PowerShell, Microsoft Graph PowerShell SDK, Terraform, Postman or curl) |
| Portals | Okta Admin Console, Entra admin center, Microsoft Graph |

## Skills demonstrated

- Okta org setup on the Integrator Free Plan, Universal Directory and custom profile attributes
- Admin MFA, break-glass admin design and testing
- Group design and group-scoped delegated administration (Help Desk Administrator)
- Reading the Okta System Log for role and scope grants
- Okta password, authenticator enrollment and app sign-in policies, including rules, priority and the Default Policy
- Per-app sign-in policy with a phishing-resistant requirement and re-authentication on every sign-in, proven with System Log evidence
- Okta SAML 2.0 app federated to a third-party service provider, assertion read in the preview and as raw XML, with the audience and ACS address deliberately broken and fixed
- OAuth 2.0 authorization code flow with PKCE and OpenID Connect on Okta and Entra ID, run by hand with curl: state and nonce checks, token exchange, and decoding of ID and access tokens
- Okta custom authorization server access policies and rules, a custom scope and a scope-bound custom claim, and diagnosing `no_matching_policy` from the System Log
- Entra client credentials with `.default`, and a recorded Okta client-credentials limitation (licensing)
- Entra ID as an OpenID Connect identity provider in Okta, with account linking limited to one group and admins excluded, and a routing rule scoped to one user
- Diagnosing failed federated sign-ins from the Okta System Log (token exchange 401, empty username transform, expired-password state)
- Okta as the identity provider for an Entra guest: researched and recorded as blocked (no second domain), not built
- SCIM 2.0 provisioning from Okta and Entra ID to a test endpoint behind a Cloudflare named tunnel: user create, update and disable and group push on both, with the request each sends compared from the endpoint's request log (the endpoint script was written by Claude and run by me)
- Reading the request log to separate what each portal reports from what was actually sent (Okta full `PUT` versus Entra single-attribute `PATCH`, boolean versus string `active`)
- Recorded unresolved behavior: Okta sending a `password` with Sync Password off, and a deprovisioned user staying in the group on the endpoint
- Okta group rules driving a joiner (added while Staged) and a mover (department change moved the user between groups), and the suspend and deactivate leaver states read from the System Log
- Found that deactivating an Okta user left the group membership in place, then built one Okta Workflows flow (User Deactivated, Remove User from Group) and confirmed the removal in the System Log
- Entra API-driven inbound provisioning: a CSV as the HR source uploaded with Microsoft's sample `CSV2SCIM.ps1` using certificate authentication, with create, update and skipped (`RedundantExport`) results read from the provisioning logs
- A leaver script (disable the account, revoke sign-in sessions) via Microsoft Graph, written by Claude and run by me, with the result checked in the audit log
- Diagnosed a misleading "empty string" parameter error to a wrong object ID (app registration instead of enterprise app)
- Role model (Employee, Finance, IT, Contractor) built as groups with app assignment: Okta group rules on a custom `workerType` attribute and Entra dynamic groups on department, tested with a Finance user and a Contractor
- Found that Okta group rules do not remove manual members (a user ended up in two role groups) and that rule values match case-sensitively; used Entra's Validate Rules to show why a disabled user was excluded from a dynamic group

- Okta custom admin role and resource set: a delegated admin scoped to one group, the users in that group and one app, tested for what she can and cannot do, with the role and resource set changed after the first test showed no users
- Found that a group in a resource set does not include its users, and that Select users by group makes the admin's scope follow group membership; read the resource set and binding events in the System Log
- Recorded unresolved behavior: an unexplained resource set warning, and a Deactivate option offered after adding Manage users that was not executed

- Okta API Services app using `private_key_jwt` against the org authorization server with one API scope, tested for what it can and cannot read (users 200, apps 403), and compared with an Okta API token that inherited a Super Admin role (the same apps call returned 200)
- Entra app registration with certificate sign-in and one Microsoft Graph application permission (admin consent on that app only), used by a credential expiry report script, with the service principal sign-in read back from the sign-in logs
- Certificate rotation with overlap on Entra: second certificate added and proven, first deleted, first then refused (`AADSTS700027`)
- Found that a new Okta API Services app requires DPoP by default, and diagnosed a client assertion signature failure and a burned private key (copied as JWK instead of PEM)
- Scripts for this topic written by Claude and run by me

- Read-only access review from the APIs: an Okta REST report using an API token from a dedicated Read-only Administrator, and an Entra report using delegated Microsoft Graph read scopes, each covering users and groups, MFA enrollment, stale accounts and privileged roles, plus a script that builds one Markdown evidence report from the output
- Found that a Read-only Administrator token cannot read Okta role assignments (HTTP 403 on both endpoints tried), changed the script to report "not collected" instead of failing, and recorded the cause as not isolated
- Compared the Entra MFA report with the portal: the one missing user is missing from Microsoft's own report too; recorded the cause (a disabled account) as likely, not confirmed
- Caught a wrongly assigned Super Administrator role on the reporting user before any token was created, and cleaned up afterwards (token revoked, token file and user deleted)
- Scripts for this topic written by Claude and run by me; a redacted sample report is in `sample-output/`

- Managed Okta and Entra objects as code with Terraform (an Okta group, bookmark app, password policy and rule; an Entra group, app registration and report-only Conditional Access policy), with remote state in HCP Terraform and no state or secrets committed
- Ran plan and apply through GitHub Actions: plan on a pull request, apply after merge behind an approval on a `production` environment, Entra signing in with OIDC (no client secret in GitHub), and plan output filtered because the repo's logs are public
- Detected and reverted configuration drift made in the Okta and Entra portals, and changed a password policy through a pull request end to end
- Recorded unresolved behavior: the Okta password policy create returned a bare 400 and worked only with the recovery settings set to INACTIVE (reason not confirmed)
- Terraform files and workflow written by Claude, placed and run by me

## Compliance mapping (NIST and SOC 2)

Maps each topic to NIST SP 800-63 and 800-53 control families, and to the SOC 2 access criteria the evidence would support. It is a planning map: it shows what each topic's evidence could support, not a claim of compliance.

| # | Topic | NIST 800-63 | NIST 800-53 families | SOC 2 criteria |
|---|---|---|---|---|
| 1 | Org, admin roles, directory | Identity proofing and account setup | AC (account management, least privilege), IA (identification and authentication), AU (audit events) | CC6.1, CC6.2, CC6.3 |
| 2 | Authentication policies and MFA | AAL2/AAL3 authenticators | IA, AC | CC6.1 |
| 3 | SAML SSO | Federation assertions (63C) | IA, SC | CC6.1 |
| 4 | OAuth 2.0 and OIDC | Federation (63C) | IA, AC | CC6.1 |
| 5 | Okta and Entra federation | Federation (63C) | IA, AC | CC6.1, CC6.6 |
| 6 | SCIM provisioning | Account lifecycle | AC-2, IA | CC6.2 |
| 7 | Joiner, mover, leaver | Account lifecycle | AC-2 | CC6.2, CC6.3 |
| 8 | RBAC and group-based access | Authorization | AC-2, AC-3, AC-6 | CC6.1, CC6.3 |
| 9 | Privileged access | Authenticator and session assurance | AC-5, AC-6, IA | CC6.1, CC6.3 |
| 10 | Non-human identities | Authenticator management | IA-5, AC | CC6.1 |
| 11 | Identity as code | Configuration management | CM, AC | CC8.1 |
| 12 | API automation and access reporting | n/a | AC-2, AU | CC6.2, CC6.3, CC7.2 |

## Notes

- Topic files state at the top which identity provider they use.
- Scripts live in `scripts/`. `scim_test_server.py` (Topic 6) is a test endpoint written by Claude and run by me. `leaver-disable-revoke.ps1` (Topic 7) is a leaver script written by Claude and run by me, and `hr-sample.csv` is the made-up HR file. `okta-service-app-test.ps1` and `entra-credential-expiry-report.ps1` (Topic 10) were written by Claude and run by me. `okta-access-report.ps1`, `entra-access-report.ps1` and `access-evidence-report.ps1` (Topic 12) were written by Claude and run by me, and `sample-output/access-evidence-sample.md` is their report with every sign-in name replaced. The Terraform files in `terraform/` and `.github/workflows/terraform.yml` (Topic 11) were written by Claude and placed and run by me. Microsoft's `CSV2SCIM.ps1` is Microsoft's and is not in this repo.
- Org URLs, tenant names, admin names and UPNs, object IDs, tokens, secrets, keys, certificates and Terraform state are never committed. Placeholders are used instead, and screenshots are redacted.
