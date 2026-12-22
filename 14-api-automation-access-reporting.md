# 14 - API automation and access reporting

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID.

Built a read-only access review from the APIs instead of the portals. Three scripts: one reads Okta over its REST API with an API token, one reads Entra through Microsoft Graph with a delegated sign-in, and one builds a single Markdown evidence report from the files the first two write. The reports cover users and groups, MFA enrollment, stale accounts and privileged roles. I then compared what the scripts said with the portals where I could, and wrote down where I could not.

Org URL, tenant name, admin names and sign-in names, token IDs, request IDs, my Mac's hostname and local paths are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`. The sample report in `sample-output/` has every sign-in name replaced with `user-NN` labels. All users are made up, except my own admin and break-glass accounts. Tokens and the raw report files stay on my Mac outside this repo.

The three scripts, `scripts/okta-access-report.ps1`, `scripts/entra-access-report.ps1` and `scripts/access-evidence-report.ps1`, were written by Claude and run by me. Claude did not run them. The first Okta run failed (see Troubleshooting) and the script was changed; the versions in `scripts/` are the ones that ran successfully.

---

## Concepts

- **Access reporting:** a repeatable, read-only list of who has an account, how they sign in, who has not signed in, and who holds privileged roles. It is the evidence behind an access review. A report is only as good as its definitions: what counts as "stale", whether disabled accounts are included, which MFA methods are counted.
- **Read-only by design:** the scripts only use GET requests (Okta) and `Get-*` cmdlets (Graph). The credentials are also read-only: a Read-only Administrator token on Okta, read scopes on Graph.
- **An Okta API token acts as the admin who created it.** It has that admin's role, not a role of its own. That is why I created the token as a dedicated Read-only Administrator and not as my super admin.
- **Delegated vs application permissions (Graph):** here the script signs in as me with delegated read scopes, so it sees what my account may see and nothing more. Topic 10 used an application permission with a certificate; this topic is the other way round.
- **Point-in-time evidence:** a snapshot says nothing about changes between runs, and sign-in activity on Entra is updated with a delay.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| How the script signs in | SSWS API token created by a Read-only Administrator | Delegated Microsoft Graph sign-in as the lab admin |
| What limits it | The creating admin's role | The four read scopes consented for my account |
| Users and groups | `/api/v1/users`, a user's groups | `Get-MgUser`, `Get-MgUserMemberOf` |
| MFA | A user's factors endpoint | `userRegistrationDetails` report |
| Stale accounts | `lastLogin` | `signInActivity` (interactive and non-interactive) |
| Privileged roles | A user's role assignments endpoint | Directory role assignments, active and PIM eligible |

---

## Configuration

Eight steps. 📸 marks a screenshot that is in this repo.

### 1. Save the scripts and check the Graph modules

Saved the three scripts to `~/Downloads` and ran `pwsh` to list the Graph modules. `Microsoft.Graph.Users`, `.Reports`, `.Identity.DirectoryManagement` and `.Identity.Governance` were all version 2.41.2.

### 2. Create a read-only Okta admin

Created a user named Report User in Okta, enrolled MFA (a passkey stored in the Mac keychain), signed in once in a private window, and assigned **Read-only Administrator**.

📸 ![Report User signed in to the Admin Console](images/165-okta-report-user-welcome.png)

I first assigned the wrong role. The Administrators list showed Report User as **Super Administrator**. I did not create a token. I added Read-only Administrator, removed Super Administrator, and the list then showed only Read-only Administrator.

📸 ![Administrators list: Report User as Super Administrator (wrong)](images/166-okta-report-user-wrong-super-admin.png)

📸 ![Administrators list after the fix: Read-only Administrator](images/167-okta-report-user-read-only-admin.png)

### 3. Create the API token as that user

Signed in as Report User and created a token under **Security > API > Tokens**. The Tokens list shows the token with the role **Read Only Admin**, inherited from the user. The token value was saved to a private file with mode 600 using a hidden `read -s` prompt, never pasted into chat or a screenshot. I checked the length (42 characters) before saving.

The first token saved as an empty file, so I revoked it and made a second one (see Troubleshooting). The screenshot shows the first token's entry; the second one is what the reports used.

📸 ![API token list: report-token, Read Only Admin](images/168-okta-report-token-read-only.png)

### 4. Run the Okta report

`pwsh -File okta-access-report.ps1` from the Mac. It reads the token file, follows Okta's `Link` headers for paging, and writes four reports to a local folder: users and groups, MFA (one call per user for factors), stale accounts (30 days), and admin roles (one call per user).

The first run worked for reports 1 to 3 and failed on report 4. I narrowed it with two `curl` status checks, changed the script to record "not collected" on a 403, and ran it again.

📸 ![First run: report 4 refused with E0000006](images/169-okta-report-roles-403-first-run.png)

📸 ![Two status checks (403, 403) and the second run finishing with roles not collected](images/170-okta-report-run-roles-not-collected.png)

### 5. Run the Entra report

`pwsh -File entra-access-report.ps1`. It signs in with `User.Read.All`, `Group.Read.All`, `AuditLog.Read.All` and `RoleManagement.Read.Directory`, and checks that all four were granted. My rules for this lab: leave "Consent on behalf of your organization" unticked and do not grant admin consent on the Microsoft Graph Command Line Tools app. I did not click admin consent anywhere; whether a consent prompt appeared at sign-in was not recorded. It writes the same four reports: users and groups, MFA registration, stale accounts (30 days) and directory roles (active assignments and PIM eligibility). It ran cleanly the first time.

📸 ![Entra report summary](images/171-entra-report-run-summary.png)

### 6. Spot-check against the portals

Checked what I could (see Verification). Several comparisons I did not make.

### 7. Build the evidence report

`pwsh -File access-evidence-report.ps1` reads the CSV and JSON files from the first two runs (no network calls) and writes one Markdown report: summary, privileged access, exceptions (no MFA, stale, guests), the permissions used, and the limits of the evidence. The report has real sign-in names, so it stays on my Mac. A redacted copy, with every name replaced by `user-NN`, is in [`sample-output/access-evidence-sample.md`](sample-output/access-evidence-sample.md).

### 8. Revoke and clean up

- Revoked the Okta API token in the Admin Console. The Tokens list then showed zero tokens.
- Deleted the token file on my Mac.
- Deleted Report User in Okta.
- Removed Report User's passkey from the Mac keychain (Passwords app). I did this after deleting the user; it is not in a screenshot.
- Ran `Disconnect-MgGraph` in a new session.

📸 ![Tokens list after the revoke: nothing to show](images/172-okta-tokens-empty-after-revoke.png)

---

## Verification

### Results

| Check | Okta | Entra |
|---|---|---|
| Accounts in scope | 9, plus 1 deprovisioned | 20 (2 guests, 1 disabled) |
| No MFA enrolled or registered | 2 | 17 (of 19 rows in the MFA report) |
| Stale (30 days) | 2 | 14 |
| Role assignments | Not collected (HTTP 403) | 20 rows, active and eligible |

### What I checked

- **Okta no-MFA and stale are the same two accounts.** Both are in `PROVISIONED` or `RECOVERY` state with no sign-in recorded, so they have no factor and no login. That fits.
- **Entra MFA report has 19 rows for 20 users.** The missing user is the disabled account. I searched for it in Entra ID > Authentication methods > User registration details and got "No results", so the gap is in Microsoft's own report, not in my script. Why it is missing is not confirmed; a disabled account is the likely reason.
- **Entra stale:** all 14 are "No sign-in recorded" and none are "signed in more than 30 days ago". That matches the lab: most Entra users are dummy accounts created at the start and never signed into. 13 are enabled and 1 is disabled. That leaves 6 users with a sign-in in the last 30 days. I know of 4 I signed into myself; the two guests may explain some of the rest, but I did not check.
- **Entra privileged roles:** two accounts hold permanent Global Administrator (my break-glass account and the lab admin). One account holds 11 permanent role assignments and 1 PIM-eligible role. I said these were left over from earlier labs; I did not verify that from the report. The break-glass account is the one admin with no MFA registered, which is by design here and would be a finding in production.
- **Okta role assignments could not be read** with this token (see Troubleshooting). The report says "Not collected" and points to the Admin Console instead of showing an empty table.

### Not compared

Okta counts were not compared with the Admin Console. In Entra I did not compare the user total, the MFA "Yes" count or the never-signed-in count with the portal.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Report User was created as Super Administrator | Unknown. Most likely the wrong role picked in the form; not confirmed. | Caught on the Administrators list before any token existed. Added Read-only Administrator and removed Super Administrator. |
| First token saved as an empty file (`wc -c` printed 0) | The variable was empty when the save command ran. Cause unknown; I suspect the paste never landed. | Revoked that token. Started the hidden `read -s` prompt first, pasted, checked the length (42), then saved a new token. |
| Okta report 4 failed: `E0000006` "You do not have permission to perform the requested action" | The Read-only Administrator token cannot read role assignments. Two `curl` checks (`/users/me/roles` and `/iam/assignees/users`) both returned 403. I did not test other role endpoints or find which Okta permission is missing, so the cause is likely but not isolated. My script assumed the roles were readable. | Changed the script to catch a 403 on roles, say "not collected", and carry on. The evidence report shows a "Not collected" note for that section. |
| Yellow warning: parameter `NoTypeInformation` is obsolete | PowerShell 7 no longer needs `-NoTypeInformation` on `Export-Csv` | Removed the parameter from all three scripts. Harmless. |
| Entra MFA report has one row fewer than the user count | The disabled user is not in Microsoft's registration report either (searched in the portal) | None needed. Recorded as a limitation. |
| Two directory role rows show an empty role name | Both rows are service principals ("Microsoft Office 365 Portal"). My script did not resolve a role name for them. Cause not found. | Not fixed. Recorded as unresolved. |

---

## Skipped, not tested, or unresolved

- **Okta admin roles are not in the report.** The Read-only Administrator token got 403 on both role endpoints I tried. I did not try a different role for the token, and I did not find which permission was missing. The role list for Okta came from the Admin Console (Administrators page) only.
- **Okta counts were not compared with the Admin Console.** Entra was compared only for the one missing MFA row.
- **Disabled accounts count as stale** in my Entra report. That is a choice in the script, not a finding. A disabled account is arguably not a risk.
- **Blank role names on two service principal rows** (see Troubleshooting).
- **Whether a consent prompt appeared** at the Entra sign-in was not recorded. The script confirmed all four scopes were granted. The personal consent to the Microsoft Graph Command Line Tools app stays in place.
- **Cached Graph sign-in:** `Disconnect-MgGraph` in a fresh session printed "No application to sign out from". I did not confirm whether a cached sign-in remains on my Mac.
- **Okta factor coverage:** the report reads factors per user. I did not check whether every authenticator type, including a passkey, shows up there compared with the console.
- **Scale and rate limits:** both scripts call per-user endpoints (one call per user for Okta factors and roles). With ten users this is fine. I did not test rate limits or large orgs.
- **Not scheduled:** the reports run when I run them. No alerting, no comparison between runs.
- **The scripts were not tested before the first real run.** The Okta one failed once, as above.

---

## Takeaways

- **The token is the admin.** An Okta API token carries its creator's role, so create it as the least-privileged admin that works. Here that role could read users, groups and factors but not role assignments.
- **A permission that "should" work needs a test.** I assumed a read-only admin could read roles. It could not. The script now handles that case and says so in the report instead of failing or showing an empty table.
- **Write down what a report leaves out.** The report states that Okta roles were not collected, that sign-in data lags, and that break-glass accounts are listed, not excluded. An evidence report that hides its gaps is worse than one that lists them.
- **Definitions matter more than counts.** "Stale" here includes never signed in and disabled accounts. 14 of 20 sounds alarming until you know 13 were dummy accounts.
- **Check the vendor report against the portal.** The one missing MFA row was Microsoft's gap, not a script bug, and only a portal search showed that.
- **Clean up the reporting identity.** Revoke the token, delete the token file, delete the reporting user and remove its authenticator. Reporting credentials are a standing target.
