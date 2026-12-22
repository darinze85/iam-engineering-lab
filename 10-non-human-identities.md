# 10 - Non-human identities

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID.

Built one machine identity on each side and tested what each can and cannot do. On Okta: an API Services app that signs in with a signed JWT (no password or secret) and holds one API scope, compared against a classic API token. On Entra: an app registration that signs in with a certificate and holds one Microsoft Graph application permission, used by a script that lists expiring secrets and certificates, then rotated with overlap. The Entra sign-in was read back in the service principal sign-in log.

Org URL, tenant name, admin names, IP addresses, object and request IDs are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`. All users are made up. Private keys, certificates, tokens and config files stay on my Mac outside this repo.

The two scripts for this topic, `scripts/okta-service-app-test.ps1` and `scripts/entra-credential-expiry-report.ps1`, were written by Claude and run by me. Both ran against my orgs and worked as described below. Claude did not run them.

---

## Concepts

- **Non-human identity (NHI):** an identity that is not a person: a service account, an API token, an app registration and its service principal, a managed identity. It has no MFA prompt and no one at the keyboard to notice something odd.
- **Why they are risky:** they tend to be long-lived, over-permissioned, shared, and forgotten. A leaked static credential works from anywhere until someone revokes it.
- **Controls used here:** one narrow permission each, credentials that are keys or certificates instead of shared strings, an inventory with expiry dates, rotation with overlap, and a sign-in log to check the identity's activity.

### Credential types

| Credential | What it is | Weak point |
|---|---|---|
| API token (Okta SSWS) | A static string, with the permissions of the admin who created it | Anyone holding the string is that admin until it is revoked |
| Client secret (Entra) | A password-like string for an app | Same: a string that can be copied and reused. Not built here. |
| Signed JWT with a key pair (Okta `private_key_jwt`) | The app signs a short assertion with a private key and gets a short-lived access token | The private key file must be protected. Nothing secret crosses the wire. |
| Certificate (Entra) | The app signs in with a private key whose certificate is registered on the app | Same: protect the key file. Certificates expire. |
| Managed identity (Azure) | Azure holds the credential for a resource | Needs an Azure subscription. Not built (see Skipped). |

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Machine identity object | API Services app | App registration plus its service principal (enterprise application) |
| Credential used here | Public/private key pair, signed JWT (`private_key_jwt`) | Certificate |
| What limits it | The scope granted to the app (`okta.users.read`) and the admin role assigned to it | The Graph application permission (`Application.Read.All`) with admin consent |
| Where its sign-ins are logged | System Log | Sign-in logs, Service principal sign-ins tab |
| Rotation | Add a second key, switch, delete the first | Upload a second certificate, switch, delete the first |

---

## Configuration

Nine steps. 📸 marks a screenshot that is in this repo.

### 1. Create the Okta service app

**Applications > Create App Integration > API Services.** App name `Lab-NHI-Okta-Reader`. The dialog offers a **Client definition** choice; I chose the Okta-generated client ID. The app signs in with a public/private key pair, so there is no client secret.

### 2. Add a key, grant one scope, assign a role

- **Key:** on the app's General tab, under Public keys, generated a new key and switched the display to **PEM** before copying. Saved the private half to a file readable only by me, and the Key ID and client ID to a second small config file (also private). The first key I generated was copied in the wrong format and was exposed (see Troubleshooting); it was deleted and replaced.
- **Scope:** granted `okta.users.read`, and no other Okta API scope.
- **Role:** the app also needs an admin role to call the API. The plan was Read-only Administrator. I did not capture the role page in a screenshot.
- **DPoP:** unticked "Require Demonstrating Proof of Possession (DPoP) header in token requests" on the General tab, so plain bearer tokens work (see Troubleshooting).

### 3. Run the test script

`pwsh -File okta-service-app-test.ps1` from the Mac. The script builds a signed assertion (issuer and subject are the client ID, audience is the org authorization server token URL, valid for 300 seconds), requests a token for `okta.users.read` with the client credentials grant, then calls the users API and the apps API with the token. It prints status codes, scopes and lifetime, and never prints the token.

📸 ![Token request and the two API calls](images/160-okta-service-app-token-and-scope-test.png)

### 4. Compare with an API token

Created `NHI-Demo-Token` under **Security > API > Tokens**. I chose **Any IP** (no network restriction; network zones are Topic 11). The Tokens list shows the token's role. Called the same apps API with it, then revoked it. The token was held in a shell variable only, never written to a file, and the variable and clipboard were cleared afterwards.

📸 ![Tokens list showing the Super Admin role](images/161-okta-api-token-super-admin-role.png)

### 5. Create the Entra app registration with a certificate

- Made a self-signed certificate (90 days) with OpenSSL, in a private folder only I can read.
- **Entra admin center > App registrations > New registration:** `Lab-NHI-Reporter`, single tenant, no redirect URI.
- **Certificates & secrets > Certificates:** uploaded the `.crt` file (the public half only).
- **API permissions > Add > Microsoft Graph > Application permissions:** `Application.Read.All`, then **Grant admin consent** on this app only. I did not touch the Microsoft Graph Command Line Tools app.
- Saved the client ID and tenant ID to a private config file.

📸 ![API permissions, consent granted](images/162-entra-nhi-api-permissions-consented.png)

The page also lists `User.Read` (Delegated). Azure adds it to every new registration by default; I did not add it, and the script signs in as the app, not as a user.

### 6. Run the credential expiry report

`pwsh -File entra-credential-expiry-report.ps1`. The script signs in as the app with the certificate, checks that the connection is app-only, lists every app registration's secrets and certificates with days left, and writes a CSV to a private reports folder.

📸 ![Expiry report output](images/163-entra-credential-expiry-report.png)

### 7. Find the sign-in in the log

**Entra admin center > Monitoring & health > Sign-in logs > Service principal sign-ins.**

📸 ![Service principal sign-in](images/164-entra-service-principal-signin-log.png)

### 8. Rotate the certificate with overlap

1. Made certificate 2, uploaded it, so the app had two certificates.
2. Ran the report with certificate 2: it worked.
3. Matched certificate 1 to its portal entry by the first 8 characters of its thumbprint, then deleted it.
4. Ran the report with certificate 2 again: it worked.
5. Ran the report with certificate 1: refused (see Verification).

### 9. Scan the repo for secrets

Ran a search of every text file in this repo for private key headers, `SSWS` tokens and JWT-shaped strings, and a second search for the private values on my block list. Results are in Verification.

---

## Verification

### Okta service app

| Check | Result |
|---|---|
| Token request | HTTP 200, token type Bearer |
| Scopes in the token | `okta.users.read` only |
| Token lifetime | 3600 seconds |
| GET users (scope granted) | HTTP 200 |
| GET apps (scope not granted) | HTTP 403 |

This ran against the **org authorization server**. In Topic 4 the same kind of client credentials request against a **custom authorization server** was refused. See Skipped and unresolved.

### Okta service app vs API token

| | Service app | API token |
|---|---|---|
| Credential | Signed JWT from a key pair | Static string |
| Permissions | `okta.users.read` only | Role shown in the list: Super Admin (inherits the admin who created it) |
| GET apps | 403 | 200 |
| Lifetime | Token valid 3600 seconds | Until revoked (I revoked it in the same step) |

### Entra certificate app

| Check | Result |
|---|---|
| First report run | Signed in as the app and found 5 credentials across 5 apps, none expired, all 5 flagged as expiring within 90 days (days left: 75, 76, 77, 84, 90) |
| Lab-NHI-Reporter's own certificate | 90 days left, flagged only because the test is "90 days or fewer" |
| Sign-in log | One Service principal sign-ins entry for `Lab-NHI-Reporter`, Success, at the time of the run. It shows as two rows with the same request ID. I read that as a group row and its expanded row but did not confirm it. |
| Run with certificate 2 (two certificates on the app) | Worked, listed 6 credentials (Lab-NHI-Reporter twice) |
| Run with certificate 2 after certificate 1 was deleted | Worked. I did not record how many credentials it listed. |
| Run with certificate 1 after it was deleted | Refused: HTTP 401, `invalid_client`, error `AADSTS700027`, "The certificate with identifier used to sign the client assertion is not registered on application", reason "The key was not found" |

Together these show the rotation worked: certificate 2 worked before and after, and only the deleted certificate was refused.

### Repo scan

Searched this repo's files for `BEGIN ... PRIVATE KEY`, `SSWS` followed by a token-length string, and JWT-shaped strings, and for the org host, tenant name, domain, the Mac hostname, and the IDs on my private list. Result: no matches for private keys, `SSWS` tokens, JWT-shaped strings, GUIDs or any value on my private list (the only hits for my GitHub username are the links to my Entra lab, which are public). The scan covers text files only. I checked the five screenshots by eye after redaction.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Script stopped with "Okta_Org is not set" although I had set it | Line 3 of my shell profile was `export Okta_Org=""` (empty). Found by counting characters in the variable (0). | Wrote the real org URL into that line and reloaded the profile |
| First private key was exposed on screen | Okta's key dialog shows the key as JWK by default, and I copied that instead of switching to PEM. The JWK's private fields were then visible in a screenshot. My instruction order also caused a follow-up command to be typed into a waiting `cat`. | Treated the key as burned, deleted it in Okta, generated a new key with the PEM toggle, saved it to a file with owner-only permissions |
| `invalid_client`, "The client_assertion signature is invalid" (401) | Most likely the Key ID in my config and the private key in the file came from different key generations. Not proven. | Generated one clean key, saved the key and its Key ID together; the signature was then accepted |
| `invalid_dpop_proof`, "The DPoP proof JWT header is missing" (400) | The new API Services app required DPoP by default. Claude's instruction to leave it off assumed the default was off. That was wrong. | Unticked the DPoP requirement on the app's General tab |
| Entra failure showed only `authentication failed:` with no reason | The formatted error output cut off before the Microsoft message | Reran with the exception printed in full, which gave `AADSTS700027` |

---

## Skipped, not tested, or unresolved

- **Managed identity:** needs an Azure subscription, which this lab does not have. Not built.
- **Why the Okta client credentials worked here:** the org authorization server accepted the request, while Topic 4's custom authorization server refused it. I did not find out why. A forum post I found reports the same kind of refusal for custom authorization server policy rules on Integrator orgs, but I did not confirm that with Okta.
- **The signature failure:** the key mismatch is the likely cause, not a proven one.
- **DPoP is off.** I turned it off to use plain bearer tokens. DPoP ties a token to a key, so it is the safer setting. I did not check whether the default applies to every new API Services app in the org.
- **Okta app role:** the role assignment and the app's settings page are not in a screenshot, and I did not test what the app could do beyond the two API calls.
- **API token network restriction:** created with Any IP. Zones are Topic 11.
- **Failed sign-in not checked:** I did not look for the refused certificate 1 attempt in the sign-in logs.
- **Report is manual:** the expiry report is a script I run, not an alert. I did not schedule it.
- **Certificate expiry:** the lab certificates are valid for 90 days. Certificate 2 is still on the app until the lab is cleaned up.
- **Entra sign-in rows:** the two rows with one request ID were not confirmed to be one group row and one child.

---

## Takeaways

- **A key pair beats a shared string.** The Okta service app never sent a secret. The API token is the creator's full access in one string.
- **The token inherited a Super Admin role; the service app did not.** The same apps call gave 200 with the token and 403 with the app, so the app's one scope really did limit it.
- **Defaults change.** A new Okta API Services app required DPoP without my asking. Read the General tab of a new app instead of assuming.
- **Rotation needs overlap.** Add the new credential, prove it works, delete the old one, then prove the old one is refused. Deleting first leaves a gap.
- **Inventory the expiry dates.** A short script found every secret and certificate in the tenant, including ones belonging to other apps, with days left.
- **Never paste a key into a screen you may screenshot.** One key was burned for that.
