# 03 - SAML SSO with Okta as IdP

**Identity provider:** Okta (Entra used for naming comparison only, nothing was built in Entra in this topic)

Pointed an Okta SAML app at a free third-party SAML test service provider, signed a test user in through it, and read the assertion in the Okta preview, on the service provider's page, and as raw XML. Then broke the configuration on purpose twice (wrong audience, wrong ACS address), recorded what each break did, and fixed it. The first break did not fail on this test site, which is itself a finding.

Org URL, org and app IDs, the admin sign-in name, the signing certificate, the raw assertion and IP addresses are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<admin>`.

---

## Concepts

- **Federation:** a trust relationship between two separate systems. One system (the identity provider, IdP) authenticates the user. The other (the service provider, SP) accepts that result instead of holding its own credentials for the user. Here Okta is the IdP and the test site is the SP. The site never sees Priya's password or passkey.
- **SAML:** Security Assertion Markup Language, an open XML standard for passing an *assertion* from an IdP to an SP. The assertion is a signed statement about the user: who they are, when the statement is valid, who it is for, and how they signed in. The browser carries it from Okta to the site.
- **Assertion:** the signed statement itself. Ours contained a NameID, a validity window (`NotBefore` and `NotOnOrAfter`), an audience, a bearer confirmation, and an authentication statement. It contained no attributes.
- **NameID:** the identifier the SP uses for the user. Here it was the Okta username in format `unspecified`.
- **Audience Restriction:** the assertion names the one service it is meant for. The SP is supposed to reject an assertion addressed to a different audience, so a token issued for app A can't be replayed at app B. Okta calls the setting Audience URI (SP Entity ID). The SP publishes the matching value as its `entityID` in its metadata.
- **Single sign-on URL, Recipient URL and Destination URL:** normally the same address, the SP's assertion consumer service (ACS). They sit in different places and are checked for different reasons.

| Value | Where it appears | What it does |
|---|---|---|
| Single Sign On URL | Okta setting | Where the browser is sent with the response, so where the assertion is delivered |
| Destination URL | `Destination` attribute on the signed Response | Says who the whole message was addressed to, so the SP can compare it with its own address |
| Recipient URL | `Recipient` in the assertion's bearer `SubjectConfirmationData` | Says who may use this assertion, so a captured copy can't be replayed at a different endpoint |

Okta has a checkbox, "Use this for Recipient URL and Destination URL", that copies the SSO URL into the other two. In this lab all three always changed together, so I never tested them disagreeing and make no claim about what a given SP does when they differ.

- **IdP-initiated vs SP-initiated SSO:** IdP-initiated starts at Okta (the user clicks the app tile). SP-initiated starts at the app, which sends an authentication request to the IdP first. I tested IdP-initiated only.
- **Signing:** Okta signed both the Response and the Assertion with RSA-SHA256 and SHA-256 digests, using the app's signing certificate.

### Okta vs Entra (naming only, nothing built in Entra here)

| SAML concept | Okta | Entra |
|---|---|---|
| Where the assertion is posted (ACS) | Single Sign On URL | Reply URL |
| SP identifier checked as audience | Audience URI (SP Entity ID) | Identifier (Entity ID) |
| IdP identifier in the assertion | Issuer | Microsoft Entra Identifier |
| IdP sign-in endpoint | Sign on URL | Login URL |
| IdP sign-out endpoint | Sign out URL | Logout URL |
| Signing key | Signing certificate (per app) | SAML signing certificate (per app) |
| Metadata to give the SP | Metadata URL | App Federation Metadata URL |

---

## Configuration

### 1. Start from the SAML app built in Topic 2

`Lab-Finance-SAML` already existed from Topic 2, with placeholder values (`https://example.com/sso` for the sign-on, recipient and destination URLs and `example.com/audience` for the audience). Priya was already assigned, and the `Finance-Strict` sign-in policy was attached to it.

![SAML settings with placeholder values](images/38-saml-settings-placeholders.png)

The app's metadata page lists the metadata URL, sign on URL, sign out URL, issuer and signing certificate. The values are blacked out.

![Metadata details](images/37-saml-app-metadata-details.png)

### 2. Read the SAML settings form

**Applications > Lab-Finance-SAML > General > SAML Settings > Edit.** The form has Single sign-on URL (with the "Use this for Recipient URL and Destination URL" checkbox ticked), Audience URI (SP Entity ID), Default RelayState, Name ID format, Application username and Update application username on.

![SAML wizard general settings](images/39-saml-wizard-general-settings.png)

The settings view also lists advanced values: SAML Single Logout Disabled, SAML Signed Request Disabled, authnContextClassRef `PasswordProtectedTransport`, Honor Force Authentication Yes, Assertion Inline Hook none, and SAML Issuer ID `http://www.okta.com/${org.externalKey}`.

![Advanced SAML settings](images/40-saml-advanced-settings.png)

In my console the edit flow was: general settings, a preview step, then a feedback page with an "internal app" checkbox. I did not find an Attribute Statements or Group Attribute Statements section anywhere in it, so none were configured. I did not investigate why.

### 3. Get the service provider's values

The test SP (`sptest.iamshowcase.com`) offers its metadata as a download. Its metadata states `entityID="IAMShowcase"`, an ACS location of `https://sptest.iamshowcase.com/acs` over HTTP-POST, `WantAssertionsSigned="true"` and `AuthnRequestsSigned="false"`, and lists `unspecified` and `emailAddress` NameID formats.

![Test SP metadata](images/42-test-sp-metadata.png)

### 4. Enter the SP's values in Okta

- Single sign-on URL: `https://sptest.iamshowcase.com/acs`, with the box ticked so Recipient and Destination use it too
- Audience URI (SP Entity ID): `IAMShowcase`
- Name ID format: Unspecified, Application username: Okta username, Update application username on: Create and update

![SAML settings with the SP's values](images/43-saml-settings-sp-values.png)

![Saved SAML settings](images/44-saml-settings-saved.png)

### 5. Preview the assertion

On the preview step, **Preview the SAML Assertion** first failed with "admin is not assigned to this app instance". I assigned my admin account to the app and the preview then rendered. It showed the issuer, a NameID, a bearer `SubjectConfirmationData` with a `Recipient`, a 10-minute `Conditions` window, an `AudienceRestriction`, an `AuthnStatement` and **no `AttributeStatement`**. The admin's NameID and the issuer are blacked out.

![Assertion preview](images/41-saml-assertion-preview.png)

I tested as Priya from here on, because the admin's Okta username carries the tenant name.

### 6. Sign in as Priya (IdP-initiated)

In a private window: signed in to Okta as Priya, opened her end-user dashboard from the grid icon beside her name (she is a Help Desk admin, so a plain sign-in lands in the admin console), clicked the Lab-Finance-SAML tile and completed the passkey prompt. By my account, the passkey prompt appeared before the test site loaded. The site then greeted `priya.nair@example.com`.

![Federated page](images/45-sp-federated-page.png)

### 7. Read what the site received

- NameID `priya.nair@example.com`, format `urn:oasis:names:tc:SAML:1.1:nameid-format:unspecified`
- "No attributes found in SAML assertion"
- Status `Success`, hashing algorithm SHA256, an issuer (blacked out) and an assertion ID
- `NotBefore` 21:23:00Z and `NotOnOrAfter` 21:33:00Z, a 10-minute window around an issue time of 21:28:00Z
- Audience `IAMShowcase`

![NameID format](images/46-sp-nameid-format.png)

![Attribute and assertion details](images/47-sp-assertion-details.png)

![Conditions and audience](images/48-sp-conditions-audience.png)

I also read the raw assertion XML (not committed, it contains the issuer and certificate). It confirmed: both the Response and the Assertion are signed (RSA-SHA256) with the same certificate, `Destination` and `Recipient` both equal the ACS address, the bearer confirmation expires at the same time as the `Conditions` window, there is no `AttributeStatement`, and the `AuthnContextClassRef` is `urn:oasis:names:tc:SAML:2.0:ac:classes:PasswordProtectedTransport`.

### 8. Break 1: wrong audience

Changed Audience URI from `IAMShowcase` to `IAMShowcase-wrong`, saved, logged out of the test site, and clicked the app tile again as Priya.

**Result:** the site still showed "successfully federated". To rule out an old site session, I read the page: the validity window was new (`NotBefore` 21:34:54Z, not the earlier 21:23:00Z) and the audience read `IAMShowcase-wrong`. Okta sent the wrong audience and this test site accepted it. I record this as behavior of this site only, not a general statement about SPs, and not as proof that it validates nothing.

![Wrong audience accepted](images/49-sp-audience-wrong.png)

Restored the audience to `IAMShowcase`.

### 9. Break 2: wrong ACS address

Set Single sign-on URL to a wrong path. I asked for `acsx` but typed `acx`; the saved value in all three fields (SSO, Recipient, Destination) was `https://sptest.iamshowcase.com/acx`. Logged out of the site, clicked the tile as Priya, and passed the passkey prompt.

**Result:** the site returned a generic error page ("Something went terrible wrong!", no code or detail), at the address `https://sptest.iamshowcase.com/acx`. The domain is the test site, not Okta.

![Settings saved with the wrong path](images/50-saml-settings-acx.png)

![Error page](images/51-sp-error-page.png)

![Address bar showing the wrong path](images/52-sp-address-bar-acx.png)

### 10. Read the System Log for the failed attempt

**Reports > System Log**, searched for the app. For the failed attempt, Okta logged success at every step (times are local):

| Time | Event | Result | Detail |
|---|---|---|---|
| 16:43:12 | Update application (twice) | SUCCESS | By my admin account on the app, matching the timing of the URL edit |
| 16:43:31 | Evaluation of sign-on policy | CHALLENGE | Catch-all Rule on Lab-Finance-SAML |
| 16:43:35 | Authentication of user via MFA | SUCCESS | iCloud Keychain authenticator |
| 16:43:35 | Verify user identity | SUCCESS | Security Key or Biometric |
| 16:43:36 | User single sign on to app | SUCCESS | Priya Nair, Lab-Finance-SAML |

![System Log](images/53-system-log-sso-success.png)

So the failure was visible only on the service provider's side. Okta recorded that it signed Priya in and sent her to the app.

### 11. Fix and re-test

Set the SSO URL back to `https://sptest.iamshowcase.com/acs` (Recipient and Destination follow), saved, logged out of the site, and signed in again as Priya.

![Settings restored](images/54-saml-settings-restored.png)

**Result:** the site accepted the assertion again. The page showed a fresh window (`NotBefore` 01:07:31Z on the next UTC day) and audience `IAMShowcase`.

![Re-test conditions and audience](images/55-sp-retest-conditions.png)

---

## Verification

| Check | Evidence | Result |
|---|---|---|
| Okta signs a SAML assertion for the app | Preview and raw XML: Response and Assertion both signed, RSA-SHA256 | Confirmed |
| Test SP accepts the assertion | Page greets `priya.nair@example.com` with the NameID shown | Confirmed |
| Per-app policy applied | Passkey prompt before the site loaded (my account), System Log shows CHALLENGE then MFA success then SSO success | Confirmed |
| No attributes sent | Preview, SP page and raw XML all show none | Confirmed |
| Validity window | 10 minutes, starting 5 minutes before issue | Confirmed |
| Wrong audience rejected | Not rejected by this site | Observed: site accepts a mismatch |
| Wrong ACS path fails | Generic error page at the wrong path | Confirmed on the site side |
| Okta flags the ACS failure | System Log shows SUCCESS | Okta does not show it as a failure |
| Fix restores access | Fresh assertion accepted | Confirmed |

---

## Skipped, not tested, or unresolved

- **Browser SAML tracer:** the plan called for one. I used the Okta preview, the SP's own display and the pasted raw assertion instead.
- **SP-initiated SSO:** not done. It needs Okta's metadata uploaded to a third-party site.
- **Signature or certificate break:** not done. I did not test whether this SP validates the signature.
- **Expired or early assertion (clock skew):** not tested.
- **Recipient or Destination disagreeing with the SSO URL:** not tested.
- **Attribute statements and group attribute statements:** none configured, and I did not find the section in my console. Reason not investigated.
- **`AuthnContextClassRef` stays `PasswordProtectedTransport`** even though `Finance-Strict` requires a passkey. The app's advanced setting for authnContextClassRef shows the same value. I did not change the setting to see whether the assertion changes.
- **Why the SP accepted a mismatched audience:** not known. I did not look at the SP's behavior beyond what it displayed.
- **Whether the error page came from the site's routing or something else:** only the address and the generic page were captured, no HTTP status.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Assertion preview failed: "admin is not assigned to this app instance" | The previewed user (my admin) was not assigned to the app | Assigned the admin account to the app. It is a cleanup item. |
| Priya's sign-in landed in the admin console, not her app tile | She holds a Help Desk admin role | Opened her end-user dashboard from the grid icon beside her name |
| Wrong audience, but the site still said "federated" | This site did not reject the mismatched audience (observed) | Confirmed with the new validity window and the `-wrong` audience on the page, then restored the audience |
| ACS typo: asked for `acsx`, saved `acx` | Typing error | Still a wrong path, so the break held. Recorded as `/acx`. |
| Address-bar screenshot was ambiguous (cursor in the box, dropdown open) | The bar was mid-edit | Read the saved value in Okta instead |
| Generic error page, no detail | The site returned a catch-all error for the wrong path | Read the System Log and the Okta settings to establish what Okta did |
| System Log showed SUCCESS for a sign-in that ended in an error | Okta recorded issuing the assertion, and does not log the SP's response | Used the SP page as the evidence of failure |
| Attribute statements section not found | Not known | Recorded as none configured |

---

## Takeaways

- Federation means the SP trusts the IdP's signed assertion and never handles the user's credentials.
- An SP-side SAML failure may not appear in the IdP's logs: Okta logged success for a sign-in the site rejected. Start at the SP's error and compare its configured ACS and entity ID with Okta's.
- SSO URL, Recipient and Destination should all name the same ACS address. Okta can fill the last two from the first.
- The audience is the SP's `entityID`. Never assume the SP enforces it: this test site did not.
- The assertion's validity window is short (10 minutes here), so clock drift between IdP and SP is a real failure cause. Not tested here.
- A per-app policy (phishing-resistant, re-authenticate every time) runs at Okta before the assertion is issued, and the assertion does not show it: `AuthnContextClassRef` stayed `PasswordProtectedTransport`.
- When a break doesn't fail, record that and prove it with the evidence, not with an assumed cause.
