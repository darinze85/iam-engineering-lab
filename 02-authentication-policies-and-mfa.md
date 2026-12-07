# 02 - Authentication policies and MFA

**Identity provider:** Okta (Entra used for comparison only, nothing was built in Entra in this topic)

Built the three Okta policy layers that control how users authenticate: a password policy, an authenticator enrollment policy, and an app sign-in policy. Found that new password and enrollment policies enforce nothing until a rule is added, attached a stricter policy to a test SAML app, and proved it with a real sign-in and the System Log.

Org URL, admin names, the QR enrollment code and IP addresses are blacked out in the screenshots. Placeholders: `<okta-org>`, `<admin>`.

---

## Concepts

- **Password policy** (Security > Authenticators > Setup > Password): length, complexity, history, lockout and breached credential protection. It applies to a group.
- **Authenticator enrollment policy** (Security > Authenticators > Enrollment): which authenticators a group must enroll (Required), may enroll (Optional) or can't use (Disabled).
- **App sign-in (authentication) policy** (Security > Authentication Policies > App sign-in): how a user must authenticate to a specific app, including how many factors and how often to re-prompt.
- **Rules:** a policy is a container. A password or enrollment policy with no rule is not applied. Okta shows a warning icon and says policies without rules will not be applied to users.
- **Order:** policies are evaluated top down, and the Default Policy is last, so it catches anyone a custom policy doesn't match.
- **OIE notice:** Okta's own banner on the Password page says password policy is evaluated alongside enrollment policy, so a password policy can require enrolling email or a security question, and users are offered Phone or Okta Verify even if those are Optional or Disabled.
- **Phishing-resistant factor:** an authenticator that can't be replayed to a fake site, such as a passkey (FIDO2 WebAuthn) or Okta Verify FastPass. A push approval or a one-time code is not phishing resistant.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Which authenticators exist and who may enroll | Enrollment policy | Authentication methods policy |
| Per-app sign-in requirement | App sign-in policy and rules | Conditional Access policy targeting an app |
| Re-prompt frequency | Re-authentication frequency in the rule (every time, or after N hours) | Sign-in frequency |
| Require phishing-resistant MFA | "Phishing resistant" possession constraint | Authentication strength |
| Lockout | Lockout setting in the password policy | Smart lockout |
| Test safely first | Assign to one test user | Report-only mode |

---

## Configuration

### 1. Review the default enrollment policy

**Security > Authenticators > Enrollment > Default Policy** (assigned to Everyone) requires Password, and lists Google Authenticator, Okta Verify and Passkey as Optional. I did not record what is in its Disabled list.

![Default enrollment policy](images/13-default-enrollment-policy.png)

### 2. Password policy for employees

**Security > Authenticators > Setup > Password > Add New Password Policy:** `PW-Employees`, assigned to the group `UG-Employees`. Settings as shown:

- Minimum length 12, requires lowercase, uppercase and a number, no symbol requirement, must not contain part of the username
- Password history: last 4 passwords enforced
- Lock out the user after 5 unsuccessful attempts, with no automatic unlock, no lockout email
- Breached credentials protection enabled, with the user logged out of Okta immediately

I did not record whether breached credentials protection was already enabled or whether I turned it on, so I make no claim about the default.

![Password page with the OIE notice](images/14-password-policy-oie-notice.png)

![Password requirements](images/15-password-policy-requirements.png)

![Lockout and password age settings](images/16-password-lockout-settings.png)

### 3. Add a rule so the password policy applies

The new policy showed a warning triangle. Its bottom says **No rules set up. Policies without rules will not be applied to users.** Added `PW-Employees-Rule`: priority 1, Active, access **Change, Reset, Unlock**. The triangle disappeared.

![No rules warning](images/17-password-policy-no-rules-warning.png)

![Rule added](images/18-password-policy-rule-applied.png)

Self-service reset and unlock normally depend on recovery factors such as email. The test users have `example.com` addresses that can't receive mail, so those paths can't be exercised here.

### 4. Enrollment policy for employees

**Security > Authenticators > Enrollment > Add a policy:** `Enroll-Employees`, assigned to `UG-Employees`, priority 1 above the Default Policy.

| Authenticator | Setting |
|---|---|
| Password | Required |
| Okta Verify | Required |
| Google Authenticator | Optional |
| Passkey (FIDO2 WebAuthn), any WebAuthn authenticator | Optional |

It showed the same "no rules" warning, so I added `Enroll-Employees-Rule` (Active). I did not record the options on the rule screen.

![Enrollment policy priority](images/19-enrollment-policy-priority.png)

![Enrollment policy authenticators](images/20-enrollment-policy-authenticators.png)

![Enrollment policy rule](images/21-enrollment-policy-rule.png)

### 5. Look at the app sign-in policies

**Security > Authentication Policies** has two cards: **App sign-in** and **Okta account management** (enrollment, password reset and recovery). Under App sign-in the policies are:

| Policy | Notes |
|---|---|
| Any two factors | Default, applies to 3 apps |
| Okta Admin Console | Application-specific policy |
| Okta Browser Plugin | |
| Okta Dashboard | |
| Okta OIN Submission Tester | |

The rule I read first was a `Catch-all Rule`: any request, allowed with any 2 factor types, re-authentication every 12 hours. I did not capture which of these policies that screen belonged to.

![App sign-in policies](images/24-app-signin-policy-list.png)

### 6. A test app that can carry a policy

Created `Lab-Finance-App` from the App Catalog as a **Bookmark App**. Its Sign On tab shows only **Bookmark-only** under Sign on methods, and no authentication policy section, so it can't demonstrate a per-app policy.

![Bookmark app Sign On tab](images/25-bookmark-app-no-policy.png)

Created `Lab-Finance-SAML` instead (Applications > Create App Integration > SAML 2.0) with placeholder `example.com` URLs. Its Sign On tab has a **User authentication** section using the policy **Any two factors**. Real SAML configuration is Topic 3.

![SAML app uses Any two factors](images/26-saml-app-default-policy.png)

### 7. Create the stricter policy

**Authentication Policies > App sign-in > Add a policy:** `Finance-Strict`, described as phishing-resistant MFA for sensitive apps. Unlike the password and enrollment policies, it was created with a default `Catch-all Rule` (enabled, any request, allowed with any 2 factor types) and showed no warning.

![Finance-Strict as created](images/27-finance-strict-created.png)

Opening the rule (**Actions > Edit**) shows its options:

- Conditions: user type, group, user, device state (Any or Registered), device assurance policy, device platform, IP, risk and a custom expression. All were left at Any, or No policy.
- Access: Denied, or Allowed after successful authentication. Authentication: any 2 factor types.
- Possession factor constraints: **Phishing resistant** (already checked when the rule opened), Hardware protected (unchecked), Require user interaction (checked).
- Authentication methods: allow any method, disallow specific, or allow specific.
- Stay signed in option, and **When to prompt for authentication**.

![Rule conditions](images/28-edit-rule-conditions.png)

![Rule access and factors](images/29-edit-rule-access-factors.png)

![Authentication methods](images/30-edit-rule-auth-methods.png)

The one change I made: **When to prompt for authentication** from "after 12 hours" to **Every time user signs in to resource**.

![Re-authentication setting](images/31-edit-rule-reauth-frequency.png)

The saved rule reads: Possession factor constraints are Phishing resistant, Exclude phone and email authenticators, Require user interaction; Authentication methods allow any method; Re-authentication frequency is every time the user signs in to the resource. The second factor can only be Okta Verify FastPass or a passkey.

![Saved rule](images/32-finance-strict-rule-saved.png)

### 8. Attach it to the app and assign one user

On `Lab-Finance-SAML` > Sign On > User authentication > Edit, selected `Finance-Strict`. Then assigned the app to Priya individually.

![App uses Finance-Strict](images/33-saml-app-finance-strict.png)

![Priya assigned](images/34-priya-assigned-to-app.png)

---

## Verification

### Enrollment policy: Omar (in `UG-Employees`)

Signed in as Omar at the end-user address. The admin address returned a **403 Forbidden**, which is expected for a user with no admin role. Okta showed **Set up security methods**, listing only **Okta Verify** under **Required now**, with a Set up button and a Back to sign in link. There is no skip option. Password was already satisfied, and Google Authenticator and Passkey were not shown because they are Optional.

Clicking Set up went straight to a QR screen with three instructions (download Okta Verify, open it and add the account, tap Scan a QR code), plus Can't scan?, Return to authenticator list and Back to sign in. No device-type picker appeared. I stopped there on purpose, so Omar's enrollment is unfinished.

![Omar's required security methods](images/22-omar-set-up-security-methods.png)

![Omar's QR screen](images/23-omar-okta-verify-qr.png)

### App sign-in policy: Priya

Priya is a Help Desk admin (Topic 1), so signing in sent her to the admin console, not her app dashboard. I opened her dashboard from the grid icon beside her name and clicked the `Lab-Finance-SAML` tile.

- Okta stopped at the app with **Verify with a passkey** and "Biometric verification or a PIN is required to sign in with this authenticator", with Verify, Can't verify and Verify with something else.
- By my observation it did not ask for her password again.
- After the passkey the browser tried to reach `example.com`, which failed. Expected, since the URL is a placeholder.

![Passkey prompt](images/35-priya-passkey-prompt.png)

### Audit trail (System Log)

From the System Log export, Priya's events, newest sign-in (UTC times shown in the log are 5 hours ahead of local time):

| Local time | Event | Result | Target |
|---|---|---|---|
| 15:52:34 | Evaluation of sign-on policy | **ALLOW** | Okta Dashboard, Catch-all Rule |
| 15:52:39 | Evaluation of sign-on policy | **CHALLENGE** | Lab-Finance-SAML, Catch-all Rule |
| 15:53:00 | Authentication of user via MFA | SUCCESS | iCloud Keychain authenticator |
| 15:53:00 | Verify user identity | SUCCESS | Security Key or Biometric |
| 15:53:01 | User single sign on to app | SUCCESS | Lab-Finance-SAML |

The same session was allowed into the Okta Dashboard without a prompt and challenged for the sensitive app five seconds later. The log also records the policy change itself: the app was created with a policy mapping to Any two factors, and a later `policy.mapping.create` event links `Finance-Strict` to it. Her passkey is stored in iCloud Keychain.

![System Log for Priya](images/36-system-log-priya-signin.png)

### Skipped or not recorded

- The end-of-topic quiz was skipped by choice.
- Omar's Okta Verify enrollment was left unfinished by choice. My iPhone already holds Okta Verify for the admin, break-glass and Priya accounts, so it accepts several users from the same org.
- Options on the enrollment rule screen, the Default Policy's Disabled list and whether breached credentials protection was default: not recorded.
- Which authenticators Priya had enrolled before the test: not checked. The log shows she passed with an iCloud Keychain passkey.
- Whether `Finance-Strict` is stricter than `Any two factors` on the second factor: not compared, because I never read the possession constraints on `Any two factors`. The one difference I made and verified is re-authentication every time.
- Enrollment of anyone other than Priya in a phishing-resistant method: not done.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| New `PW-Employees` policy showed a warning triangle | The policy had no rule. Okta does not apply a policy without one. | Added `PW-Employees-Rule` (Change, Reset, Unlock). I first read the triangle as the informational OIE banner. It wasn't: the warning text at the bottom named the missing rule. |
| `Enroll-Employees` policy showed the same warning | Same cause: no rule | Added `Enroll-Employees-Rule` |
| Omar got a 403 on the admin address | He has no admin role, and the admin console is for admins | Used the end-user address, which is the same address without `-admin` |
| Opening the end-user address as Priya landed in the admin console and the SSO Apps tile looked blocked | Priya is a Help Desk admin, so she is sent to the console. The SSO Apps tile is a count of apps, not a blocked section. | Opened her dashboard from the grid icon beside her name |
| `Lab-Finance-App` (Bookmark App) has no policy section | The Bookmark App's Sign On tab only offers a sign-on method | Created `Lab-Finance-SAML` for the policy test, and kept the bookmark app for the exit plan |
| A "protected action" message mentioning pop-ups appeared during the rule edit | Not determined. I never captured its full text. | Not resolved. The rule saved normally. |
| `Enroll-Employees-Rule` appears as an extra rule target on every sign-on policy evaluation in the log | Not determined. It is consistent with Okta's notice that password and enrollment policies are evaluated together, but I did not confirm that. | Left as an open question. |

---

## Takeaways

- Three layers decide authentication in Okta: the password policy, the enrollment policy and the app sign-in policy. A user has to satisfy all of them.
- A password or enrollment policy with no rule does nothing. A policy that looks fine on the list can enforce nothing.
- An app's sign-in policy decides how often and with what strength a user proves who they are. A session that passes the dashboard can still be challenged for a sensitive app.
- Entra equivalents: authentication methods policy for enrollment, Conditional Access for per-app rules, sign-in frequency and authentication strength for the re-prompt and phishing-resistant requirement.
- Not every app type can carry a policy. A bookmark app can't, a SAML app can.
- Evidence matters: the log shows an ALLOW for the dashboard and a CHALLENGE for the finance app within the same minute.
