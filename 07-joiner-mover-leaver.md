# 07 - Joiner, mover and leaver automation

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID.

Built the three lifecycle events on both platforms. In **Okta**: group rules that assign users by department, then a joiner, a mover (department change), and a leaver (suspend, then deactivate), plus one Okta Workflows flow that removes a deactivated user from a group. In **Entra**: API-driven inbound provisioning with a CSV acting as the HR source, driven by Microsoft's sample PowerShell script, then a joiner, a mover, and a leaver script that disables the account and revokes sessions.

Two scripts are involved, and they have different authors:

- **Microsoft's `CSV2SCIM.ps1`** (from the `AzureAD/entra-id-inbound-provisioning` repository) reads the CSV, builds the SCIM bulk request and uploads it. It is Microsoft's script. I did not write it and it is not in this repo.
- **`scripts/leaver-disable-revoke.ps1`** was **written by Claude and run by me**. It is in [`scripts/leaver-disable-revoke.ps1`](scripts/leaver-disable-revoke.ps1). A sanitized copy of the HR file is in [`scripts/hr-sample.csv`](scripts/hr-sample.csv).

Org URL, tenant name and domain, admin names, IDs, IP addresses, client IDs, certificate details and the Mac's hostname are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`, `<tenant-domain>`, `<test-user>`. All users are made up.

---

## Concepts

- **Joiner, mover, leaver** are the three account lifecycle events. A joiner needs an account and the right access on day one, a mover needs access changed when the job changes, and a leaver needs access removed. Doing them by hand is where stale access comes from.
- **Okta group rules** assign users to groups from profile attributes, for example `department equals Finance`. A rule adds and removes members itself, and those members show as **Managed by rule** (not "Manually").
- **Okta lifecycle states** used here: **Staged** (account exists, not active), **Active**, **Suspended** (cannot sign in, account and memberships kept) and **Deactivated**. Deactivating removes app assignments, but my test user had none, so I did not see that part.
- **Okta Workflows** is Okta's no-code automation. An event card (here **User Deactivated**) starts a flow and action cards do the work. The Integrator plan shows a limit of 5 active flows.
- **Entra API-driven inbound provisioning** lets any system that can call the Microsoft Graph API push SCIM user records into Entra. There is no connector to the HR system: something has to read the source and upload it. Here that is Microsoft's script reading a CSV.
- **Matching** between the upload and Entra is by `externalId` (the CSV's WorkerID). A record that matches an existing user becomes an update, and one that already matches fully is skipped.
- **Disable is not revoke.** Setting `accountEnabled` to false blocks new sign-ins. Revoking sign-in sessions invalidates refresh tokens. Access tokens already issued can still be valid until they expire, so a leaver script does both.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| What drives the joiner | I created the user by hand; a group rule evaluated it | A CSV (the stand-in for an HR system) uploaded through an API-driven provisioning app |
| Who does the lifecycle work | The platform (group rules, lifecycle states) | My side: a script uploads the data; the platform matches and creates |
| Access follows the job | Group rule moved the user between groups when the department changed | The department attribute is updated; group effects were not examined (see unresolved) |
| Leaver states | Suspend, then deactivate | Disable (`accountEnabled` false) plus session revoke |
| Group membership after the leaver step | Still present after deactivate until a Workflows flow removed it | Not examined |
| Automation tool | Group rules and Okta Workflows, no code | Microsoft's sample script plus my own leaver script (code) |
| Where I read what happened | System Log | Provisioning logs and Entra audit logs |

---

## Configuration

**12 steps.** Steps 1 to 7 are Okta, steps 8 to 11 are Entra, step 12 is the comparison.

### Step 1 - Prep and checks

- The Topic 6 SCIM app `Lab-SCIM-Okta` had provisioning switched off ("Provisioning is not enabled"), so nothing from the last topic could push changes while I tested.
- Confirmed Okta Workflows is available on the Integrator plan.
- Confirmed the Entra app gallery offers the API-driven inbound provisioning apps.
- Existing test users were already manually in `UG-Finance` and `UG-IT` from earlier topics.

### Step 2 - Okta group rules

Created two rules under **Directory > Groups > Rules**: `Rule-Dept-Finance` (department equals Finance, assign to `UG-Finance`) and `Rule-Dept-IT` (department equals IT, assign to `UG-IT`). Both are Active.

![Okta Rules tab with both rules Active](images/116-okta-group-rules-list.png)

![The Finance rule form](images/117-okta-group-rule-form.png)

### Step 3 - Okta joiner

Created **Nina Park** with department Finance and left her **Staged**. The rule added her to `UG-Finance` while she was still Staged, and the group list showed it as managed by the rule.

![Staged user already in UG-Finance, managed by the rule](images/118-okta-staged-user-rule-added-group.png)

Activated without setting a password. The status became **Pending user action. User password selection required.** I used **Set Password & Activate**, which made her Active.

![Pending user action after activating without a password](images/119-okta-pending-user-action.png)

After a profile change the browser has to be refreshed before the Groups tab shows the new membership.

### Step 4 - Okta mover

Changed her department from Finance to IT. The rules moved her: she left `UG-Finance` and joined `UG-IT`, shown as managed by `Rule-Dept-IT`. The System Log shows the remove and the add in the same second, so I make no claim about their order.

![Groups tab after the department change](images/120-okta-mover-group-by-rule.png)

![System Log: remove from UG-Finance and add to UG-IT](images/121-okta-mover-system-log.png)

### Step 5 - Okta leaver, part 1: suspend

Suspended her. The System Log recorded three events in the same second: **Suspend Okta user**, **User logout from Okta** and **Clear user session**. She stayed in `UG-IT`. A sign-in attempt as her showed "Unable to sign in", and the System Log recorded `FAILURE` with `VERIFICATION_ERROR`.

![Suspend, logout and clear-session events](images/122-okta-suspend-system-log.png)

![Sign-in page while suspended](images/123-okta-suspended-signin-blocked.png)

### Step 6 - Okta leaver, part 2: deactivate

Deactivated her. The same "Unable to sign in" message appeared and the same `VERIFICATION_ERROR` was logged. Her Applications tab showed "No apps assigned", so I did not see deactivation remove an app assignment. Her **group membership stayed**: the Groups tab still listed `UG-IT`, and the group's People list showed her as **Deactivated, By rule `Rule-Dept-IT`**.

![Deactivated user's Groups tab still lists UG-IT](images/124-okta-deactivated-groups-tab.png)

![UG-IT People: the deactivated user is still a member](images/125-okta-deactivated-still-in-group.png)

### Step 7 - Okta Workflows: one flow

Because deactivating did not remove the membership, built the flow `Leaver-RemoveFromGroup`: the **User Deactivated** event card feeds a **Remove User from Group** card. The Integrator plan shows 0 of 5 active flows used.

![Workflows plan limits](images/126-okta-workflows-plan-limits.png)

The Okta connector needs a connection (`Okta-lab`) using the **Okta Workflows OAuth** app's client ID and secret and the org domain (the bare host, no `https://`). It was granted `okta.eventHooks.manage` and `okta.groups.manage`. Creating the connection failed at first:

![Failed to create connection](images/127-okta-workflows-failed-connection.png)

Mapping the flow: **Group ID** takes the group's ID (not its name), and **User ID** takes **Okta User > ID** from the event card. The event card also carries an **Admin** object (the person who deactivated), and mapping that ID would target the wrong person.

![Flow with the user ID mapped from the Okta User object](images/128-okta-workflow-mapped-flow.png)

The first test did nothing, because the flow was **Off**. I turned it on, reactivated the user and deactivated her again. The System Log shows **Activate**, then **Deactivate** and **Clear user session** at the same second, and 12 seconds later **Remove user from group membership**. The removal event shows a user actor and an IP address different from my own sign-in; Okta's support documentation says Workflows actions are attributed to the account that authorized the connection.

![System Log: deactivate, then removal from the group 12 seconds later](images/129-okta-workflow-removal-system-log.png)

### Step 8 - Entra: API-driven inbound provisioning app and API client

1. In the Entra admin center, added the gallery app **API-driven provisioning to Microsoft Entra ID** as an enterprise application (`HR-Inbound-Lab`).
2. **Provisioning > Get started > Connect your application > New provisioning configuration**: this app needs no credentials. On the **Properties** tab, the **email notification recipient** is mandatory (without it the job goes into quarantine when started). **Prevent accidental deletion** was Enabled, threshold 500.
3. Created an app registration `HR-Inbound-Client` to act as the uploader, with Microsoft Graph **application** permissions: `SynchronizationData-User.Upload` and `ProvisioningLog.Read.All`, plus `Application.Read.All` and `Synchronization.Read.All` (the script reads the app and its sync job), then granted admin consent. No client secret.

![Permissions on HR-Inbound-Client, admin consent granted](images/130-entra-api-permissions-consented.png)

4. Created a self-signed certificate with `openssl` (Microsoft's documentation uses the Windows certificate store, which a Mac does not have) and uploaded only the public part. The private key stays on my Mac.

```
openssl req -x509 -newkey rsa:2048 -nodes -keyout csv2scim.key -out csv2scim.crt -subj "/CN=CSV2SCIM" -days 90
chmod 600 csv2scim.key
```

![Certificate uploaded to the app registration](images/131-entra-certificate-uploaded.png)

5. Started provisioning on the Overview page. After the first upload (Step 9) the Overview showed Start provisioning greyed out and Pause available, so the job was running and not quarantined.

### Step 9 - Entra joiner from the CSV

Microsoft's script reads a CSV, maps columns to SCIM attributes with a mapping file, and posts the result as a bulk request to the app's `bulkUpload` endpoint.

The HR file has two made-up workers ([`scripts/hr-sample.csv`](scripts/hr-sample.csv)): Tessa Moreno (WorkerID 1001, Finance, no manager) and Victor Hale (1002, IT, manager 1001). Validated the mapping (the script returned `True`), then generated the payload without uploading to read it first:

```
$AttributeMapping = Import-PowerShellDataFile '../Samples/AttributeMapping.psd1'
./CSV2SCIM.ps1 -Path hr.csv -AttributeMapping $AttributeMapping -ValidateAttributeMapping
./CSV2SCIM.ps1 -Path hr.csv -AttributeMapping $AttributeMapping > payload.json
```

The certificate is loaded from the files (X509Certificate2 from PEM, because there is no Windows store) and the upload sends the tenant ID, the provisioning app's object ID and the client app's ID, all held in shell variables:

```
$cert = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile('csv2scim.crt','csv2scim.key')
./CSV2SCIM.ps1 -Path hr.csv -AttributeMapping $AttributeMapping -TenantId $tenant -ServicePrincipalId $sp -ClientId $client -ClientCertificate $cert
```

The first upload attempt failed (see Troubleshooting):

![Cannot bind argument to parameter ServicePrincipalId](images/132-entra-empty-string-error.png)

After correcting the ID, the script printed nothing, so I checked the Overview and the logs. The cycle completed with 2 records.

![Provisioning details: incremental sync completed, 2 records](images/133-entra-provisioning-cycle-details.png)

The provisioning logs show a **Create** for each user and then an **Update** one second later on Victor, all **Success**. (The rows from a later upload are in the same list; see Step 10.)

![Provisioning logs: Creates, then Updates, Success](images/134-entra-provisioning-logs-success.png)

Opening Victor's Update shows it changed one property, `manager`:

![Modified properties of the Update: manager](images/135-entra-manager-modified-property.png)

Victor's page shows Manager = Tessa Moreno, so the manager reference (1001) resolved to Tessa's account. Tessa's empty manager value caused no error. The Create did not set the manager; a separate Update set it one second later. I did not confirm why.

### Step 10 - Entra mover

Changed Victor's Department from IT to Finance in the CSV and ran the same upload command again. The log gained a new **Update** for Victor, **Success**, and Modified properties shows one change:

![Modified properties: department IT to Finance](images/137-entra-department-modified-property.png)

Victor's page now shows Department Finance, and Manager is still Tessa:

![Victor's Job information after the change](images/136-entra-victor-department-finance.png)

Tessa's row was unchanged, and her log entry is **Skipped**: "The state of the entry in both the source and target systems already match", skip reason `RedundantExport`.

![Unchanged user skipped](images/138-entra-unchanged-user-skipped.png)

The change reached Entra before the log row showed it: my first look at Victor still read IT and the provisioning log had no new row yet. Earlier, the log had also been empty several minutes after the first upload even though the users already existed. The log lags the directory.

### Step 11 - Entra leaver script

`scripts/leaver-disable-revoke.ps1` (written by Claude, run by me) signs in interactively as an admin with delegated permissions (`User.Read.All`, `User.EnableDisableAccount.All`, `User.RevokeSessions.All`), reads the user, refuses to continue if the user has no `employeeId` (so it only touches users created by the HR feed), sets `accountEnabled` to false, calls `revokeSignInSessions`, and reads the user back.

```
./leaver-disable-revoke.ps1 -UserPrincipalName <test-user>@<tenant-domain> -TenantId <tenant-id>
```

The output shows the read-back values from Graph:

![Leaver script output: accountEnabled True to False, sessions-valid-from updated](images/139-entra-leaver-script-output.png)

The sessions-valid-from time is shown in UTC. The Entra user page shows Account status **Disabled**:

![Victor Hale: Account status Disabled](images/140-entra-account-disabled.png)

The user's audit log shows **Disable account** and **Update StsRefreshTokenValidFrom** (the session revoke) plus two **Update user** rows, all Success, initiated by Microsoft Graph:

![Audit log for the leaver](images/141-entra-leaver-audit-log.png)

### Step 12 - Compare Okta and Entra and record what failed

See the comparison table in Concepts and the Troubleshooting and unresolved sections below.

---

## Verification

| Check | Result |
|---|---|
| Okta: staged user joins group by rule | Yes, added while Staged, shown as managed by the rule |
| Okta: department change moves group membership | Yes, `UG-Finance` to `UG-IT` by rule |
| Okta: suspended user blocked | Sign-in showed "Unable to sign in"; System Log `VERIFICATION_ERROR` (no reason given) |
| Okta: deactivated user blocked | Same message and same log value |
| Okta: deactivate removes group membership | **No.** Membership stayed until the Workflows flow removed it 12 seconds later |
| Okta: Workflows flow removes the member | Yes, seen in the System Log |
| Entra: CSV creates users | Yes, two Creates, Success |
| Entra: manager set from the CSV | Yes, by a separate Update right after the Creates |
| Entra: department change updates the user | Yes, one modified property (`department`) |
| Entra: unchanged record | Skipped (`RedundantExport`) |
| Entra: leaver disables account and revokes sessions | Account Disabled; audit log shows the disable and the refresh-token update |

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Activating a staged user with no password gave "Pending user action" | The user had no password and activation needs one | **Set Password & Activate** |
| Okta Workflows: "Failed to create connection" | Safari was blocking the pop-up the OAuth window needs (the connection call itself returned 200 with a redirect URL). Confirmed by the fix | Allowed pop-ups for the Okta site |
| Okta Workflows: Create button greyed out once | A trailing slash in the Domain field | Removed the slash |
| Create button greyed out other times | Not confirmed | Worked after the pop-up fix |
| Group ID field | I told myself the group name would do; the card needs the group ID | Used the ID |
| Mapping the wrong ID | The event card has both an Admin object and an Okta User object | Mapped **Okta User > ID** |
| Flow did nothing on the first deactivation | The flow was Off | Turned it on and repeated activate and deactivate |
| Flow executions showed no data | The flow was not set to save data | Used the System Log as evidence |
| Manual **Run** on the flow asked for fake event inputs | Run is for fake input | Closed it, triggered by deactivating a user |
| Entra: both `SynchronizationData-User.Upload` and `.OwnedBy` ticked | The `.OwnedBy` variant is for apps that upload for the apps they create | Kept only `.Upload` |
| Entra: payload would have had empty domains | The shell variable holding the domain was empty in that terminal tab | Reset it and regenerated the CSV and payload |
| Entra upload: `Cannot bind argument to parameter 'ServicePrincipalId' because it is an empty string` | I had pasted the object ID of the app registration (`HR-Inbound-Client`) instead of the provisioning enterprise app's. The script looks the ID up again in Graph, got no match and overwrote its own parameter with an empty value. Confirmed: the lookup the script runs returned 0 for my value | Read the enterprise app's ID from Graph by display name; the same lookup then returned 1 |
| Leaver script: 404 | A typo in the UPN, twice | Read the UPN from the CSV |
| `cut` and similar commands failed in the PowerShell tab | Wrong shell: those were zsh commands | Ran them in the zsh tab, or used `Import-Csv` |

---

## Skipped, not tested, or unresolved

- **Okta:** the **Activate** button appears on a Suspended user; I did not find out why. After reactivation, the user's status read "Password expired. User is now in one-time password mode."; cause not found.
- **Okta:** the sign-in message and the System Log give no reason for the blocked sign-in (`VERIFICATION_ERROR` in both states). My sign-in tests only prove she was blocked, not why.
- **Okta:** deactivation removing an app assignment was **not demonstrated** (the user had none). The Okta Workflows connection was granted extra scopes by default; they need reviewing at cleanup.
- **Okta Workflows:** the cards not offering the existing connection at first is unexplained.
- **Entra:** I did not test signing in as the disabled user (the account was created with an automatic password I do not know), so the sign-in block rests on the Disabled status and the audit log.
- **Entra:** after the leaver script, `Disconnect-MgGraph` printed a warning that it failed to clear the persisted token cache ("authority ... must be in a well-formed URI format"). Cause unknown. `Get-MgContext` returned nothing afterwards.
- **Entra:** Victor's **Company name** and **Employee type** are blank although the payload carried `organization` and `userType`. Not investigated.
- **Entra:** Victor's audit log has an **Add member to group** at 2:39 PM and a **Remove member from group** at 2:54 PM, shortly after the department change. I did not open them, so I do not know which group or what triggered them.
- **Entra:** whether a later CSV upload would re-enable the disabled user was not tested. The CSV leaver path (`WorkerStatus` not Active) was not tested either.
- **Entra:** the log delay (users existing before their log rows) is observed, not explained.
- Not built: Entra group effects of a mover, Okta mover for contractors, a real HR source, scheduled runs.
- The leaver script is Claude's work; the CSV upload script is Microsoft's.
- Nothing here is a compliance claim. It is evidence that supports account lifecycle controls (NIST AC-2, SOC 2 CC6.2 and CC6.3), not certification.

---

## Takeaways

- **Deactivate is not cleanup in Okta.** The deactivated user stayed in the group, so removal needed its own step (a Workflows flow here).
- **Group rules act on Staged users and keep memberships current**, which gave me a joiner and a mover without any code.
- **Entra's inbound provisioning is a pipe, not a connector.** Something has to read the HR source and upload; the platform matches on `externalId`, creates, updates, or skips.
- **A skip is a result, not a failure.** An unchanged record showed `RedundantExport`.
- **Read the log, not just the page.** The Okta sign-in page and log said almost nothing, and the Entra provisioning log lagged the directory.
- **Disable and revoke are different calls** and the audit log records them as different events.
- **Similar names caused a real error.** Two objects named `HR-Inbound-...` (an app registration and the provisioning app) had different IDs, and the script's error message ("empty string") pointed away from the real cause.
