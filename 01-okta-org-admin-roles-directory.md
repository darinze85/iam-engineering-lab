# 01 - Okta org, admin roles and directory

**Identity provider:** Okta (Entra used for comparison only, nothing was built in Entra in this topic)

Built a new Okta Integrator Free Plan org, secured admin access with MFA and a break-glass super admin, created test users, groups and a custom profile attribute, delegated a group-scoped Help Desk Administrator role, tested what that admin can and can't do, and confirmed the role grants in the System Log.

Org URL, admin names, the Entra tenant name and object IDs are removed from this write-up and blacked out in the screenshots. Placeholders: `<okta-org>`, `<admin>`, `<break-glass>`.

---

## Concepts

- **Org:** the isolated Okta environment that holds users, groups, apps and policy. It is the Okta equivalent of an Entra tenant.
- **Universal Directory:** Okta's user store. Every user has a profile of base attributes (department, user type, manager) that you can extend with custom attributes in the Profile Editor.
- **Standard admin roles:** prebuilt roles such as Super Administrator, Help Desk Administrator and Read-only Administrator. Some can be limited to specific groups or apps. Okta's docs state that you can constrain the group admin, help desk admin and group membership admin roles to everyone or to a subset of groups.
- **Break-glass admin:** a second super admin used only if the normal admin is locked out.
- **Plan limits (Integrator Free Plan):** 10 active users, 5 Workflows, no Org2Org integration, email templates not editable, per-minute rate limits. Okta's developer docs say orgs deactivate after a stretch of inactivity (the docs say 90 days, while Okta's pricing page says 180, so plan on the shorter one). Okta's support site also says admin MFA is mandatory on this plan and that disabling every MFA authenticator in the default enrollment policy can lock out the super admin.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Container | Org | Tenant |
| Top role | Super Administrator | Global Administrator |
| Scoped admin | Standard role limited to groups or apps; custom roles use resource sets | Administrative units and scoped role assignments |
| Extra user attributes | Profile Editor, custom attributes | Extension attributes, custom security attributes |
| Membership by rule | Group rules | Dynamic groups |
| Disable a user | Suspend, or deactivate | Block sign-in |
| Delete a user | Deactivate first, then delete (permanent) | Soft delete, restorable for 30 days |
| Break-glass | Second super admin, kept out of daily use | Emergency access accounts excluded from Conditional Access |

---

## Configuration

### 1. Create the org

Signed up for the Integrator Free Plan at the Okta developer sign-up page with a business email on my own domain, activated the account, set a password and enrolled Okta Verify on the iPhone.

### 2. Authenticators

**Security > Authenticators > Setup** shows five active authenticators: Email, Google Authenticator, Okta Verify, Passkey (FIDO2 WebAuthn) and Password. The Setup tab only says an authenticator is available. Which ones are required is set on the Enrollment tab (policy).

![Authenticators](images/01-authenticators-setup.png)

### 3. Break-glass super admin

Created a second admin account, assigned **Super Administrator** directly, enrolled Okta Verify and a passkey, and signed in once in a private window to prove it works. The group `UG-breakglass` holds one member.

### 4. Custom profile attribute

**Directory > Profile Editor > User (default)** has a custom `workerType` string attribute (source: Custom, with the Base attributes above it).

![workerType attribute](images/09-profile-editor-workertype.png)

### 5. Test users

Five made-up users in a CSV, imported with **Directory > People > More actions > Import users from CSV**. The import dialog offers two options: "Automatically activate new users" and "Do not create a password and only allow login via Identity Provider". See Troubleshooting for what happened with activation.

| User | department | workerType |
|---|---|---|
| Maya Chen | Finance | Employee |
| Omar Haddad | Finance | Employee |
| Priya Nair | IT | Employee |
| Leo Martins | IT | Employee |
| Sam Okafor | Marketing | Contractor |

![CSV import dialog](images/02-import-csv-dialog.png)

### 6. Groups

Members added manually (rules come in Topic 7):

| Group | Members |
|---|---|
| `UG-Employees` | Maya, Omar, Priya |
| `UG-Finance` | Maya, Omar |
| `UG-IT` | Priya |
| `UG-Contractors` | Sam |
| `UG-breakglass` | one member (the break-glass admin) |

Leo was left out of every group (see Troubleshooting).

![Groups](images/04-groups.png)

### 7. Delegated Help Desk Administrator

**Security > Administrators > Add administrator:** Priya, role **Help Desk Administrator**, constrained to the group `UG-Finance`. The assignment screen states that standard roles cannot be constrained to resource sets and must be constrained to apps or groups. That is the reason Topic 9 uses custom roles with resource sets.

![Assignment](images/06-help-desk-assignment.png)

![Scope: UG-Finance](images/07-help-desk-scope-ug-finance.png)

![Administrators page](images/05-administrators.png)

---

## Verification

### Directory

7 of 7 users in **Directory > People**.

![People](images/03-people-directory.png)

### Break-glass sign-in

Signed in as the break-glass admin in a private window with no existing session. It worked.

### Help Desk boundary test (signed in as Priya)

| Test | Result |
|---|---|
| Reset Maya's password (in `UG-Finance`) | Worked. Maya's status changed to **Password reset**. |
| Find Sam (not in `UG-Finance`) | Sam does not appear in Priya's People list at all. |
| See the super admin accounts | Not visible in her list. |
| Create a group | Unavailable. |

Priya's People list shows 3 of 3: Maya, Priya and Omar. She sees **Reset passwords** and **More actions**. Priya appears in her own list even though she is not a member of `UG-Finance`. I did not confirm why (a likely explanation is that Okta always shows an admin their own user, but I did not verify that).

![Priya's view](images/08-help-desk-admin-view-people.png)

### Audit trail (System Log)

Searched **Reports > System Log** for `user.account.privilege.grant`. Five events:

| Time | Event |
|---|---|
| Dec 06 20:27 | Okta System granted a role to the first admin (created at sign-up) |
| Dec 06 20:48 | Role granted to an earlier break-glass account (replaced and deleted later) |
| Dec 06 21:03 | Role granted to the current break-glass account |
| Dec 07 14:21 | Role assigned to Priya (two events at the same second) |

![System Log](images/10-system-log-role-grants.png)

The two Priya events show Okta logs the role and the scope separately:

- `ROLE_ASSIGNED` with the role `HelpDeskAdmin`
- `ROLE_TARGET_ASSIGNED` with the role `HelpDeskAdmin` and the target resource group `UG-Finance`

![Role assigned](images/11-log-role-assigned.png)

![Scope target assigned](images/12-log-scope-target-assigned.png)

### Skipped or not recorded

- The end-of-topic quiz was skipped by choice.
- Enrollment tab (default enrollment policy): not reviewed in detail, so I make no claim about which authenticators are required. Topic 2 covers it.
- Where the break-glass passkey is stored: not recorded.
- Okta Verify for both admin accounts is enrolled on the same iPhone, so the phone is a shared dependency and the passkey is the independent fallback. That is a lab limitation. In production the break-glass account would use a separate hardware key.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| All test users were activated before I had decided how they would get passwords, and their made-up addresses can't receive activation mail | I activated all five users by mistake. The import dialog's activation option is built around activation emails. | Four users ended up Active and were usable for the tests (Priya signed in, Maya's password was reset). Better approach: create made-up users with **Add person** and **I will set password**, or leave auto-activate unchecked and activate one at a time. |
| One test user (Leo) stuck in **Pending user action** | I activated, deactivated and activated him again while retrying the steps. I did not confirm the exact cause in the console. | Not resolved. Left in place, outside every group and the Help Desk scope. A clean fix would be to delete the user and recreate it with a set password. |
| First break-glass account used an address from the Entra tenant | Created before settling on the break-glass design, and it ended up deactivated | Replaced it with a new break-glass account and deleted the old record. I did not record why the first one was deactivated. The earlier role grant is still in the System Log. |
| **Everyone** group showed 8 people, but only 7 accounts were expected | The deleted-later first break-glass record was still in the org | After deleting it, the count and People list showed 7. |
| Maya shows **Password reset** after the Help Desk reset | Expected: the account stays in that state until the user sets a new password | None needed. Set a new password before using Maya in later tests. |

Not hit but documented:

- In the scope dialog, Okta states that if no resources are added the role constraint defaults to the entire organization. Removing the last group from a scoped admin would therefore widen the role to everyone.
- Disabling all MFA authenticators in the default enrollment policy can lock out the super admin on this plan (from Okta's support site). I did not change that policy.

---

## Takeaways

- Scope an admin as narrowly as the job needs: a Help Desk Administrator limited to one group could reset one department's passwords and could not see other users or create groups.
- A scoped role is two logged events (role grant and target grant). Check both when auditing.
- Standard Okta roles scope to groups or apps; resource sets belong to custom roles (Topic 9).
- Keep break-glass accounts boring: a direct Super Administrator assignment, factors that don't depend on one device, and a tested sign-in.
- Counting users matters on a 10-user plan. Check the People page after imports and cleanups.
- Don't use unreachable email addresses with an activation-by-email flow. Set passwords directly for made-up users.

**Compliance mapping (supports, not certifies):** NIST 800-53 AC-2 (account management), AC-6 (least privilege), IA-2 (identification and authentication) and AU-2 / AU-12 (audit events). SOC 2 CC6.1, CC6.2 and CC6.3 for logical access, provisioning and least privilege.
