# 05 - Federation between Okta and Entra

**Identity providers:** Okta (Integrator Free Plan org, relying party) and Microsoft Entra ID (identity provider, OpenID Connect app registration)

Built one direction of federation: **Entra as an identity provider in Okta**, so a test user types her username at Okta, is sent to Microsoft to sign in, and comes back to Okta signed in. Getting there took four distinct failures, each read from the Okta System Log. The other direction (Okta as the identity provider for an Entra guest) was **not built**: it needs a second email domain with DNS I control, and the lab has only one. That is recorded below with the reasons, not skipped quietly.

Org URL, tenant ID and name, client ID, IdP ID, IP addresses, the admin sign-in name and the test user's address are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant-id>`, `<client-id>`, `<test-user>`.

---

## Concepts

- **Federation** is a trust between two identity systems. One (the **identity provider**, IdP) authenticates the user. The other (the **relying party**) accepts that result instead of asking for a password of its own.
- **Inbound and outbound** depend on whose point of view you take. In this lab:

| Direction | Who trusts whom | Status |
|---|---|---|
| Inbound to Okta | Okta (relying party) trusts Entra (IdP) over OIDC. The user signs in at Microsoft and ends up in Okta. | Built |
| Outbound from Okta | Entra trusts Okta (IdP) for an invited guest, using a SAML or WS-Fed identity provider entry in Entra. | Not built (see below) |

- **What Okta needs for an OIDC identity provider:** a client ID and secret from an app registration at the other side, that side's endpoints (issuer, authorization, token, JWKS), the scopes to request, an **IdP username expression** (which value from the token identifies the user), and a rule for matching that value to an Okta user.
- **Account linking:** when Entra says who signed in, Okta looks for an existing Okta user to link to. If nothing matches, Okta can either create a user on the spot (just-in-time, JIT) or reject the sign-in.
- **Routing rules:** the Okta list that decides which users are sent to which identity provider. A broad rule can send admins to the wrong place, so the rule here matches exactly one username.
- **IdP usage "SSO only":** Okta's own help text on the form says it evaluates a sign-in from the IdP as a password (knowledge) factor.
- **Entra side:** a **web** app registration with a redirect URI (Okta's callback address) and a client secret. In Entra a user's sign-in name (user principal name, UPN) and their **Email** attribute are separate fields. The `email` claim in a token is built from the Email attribute, not the UPN.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Object that holds the trust when it is the relying party | Identity Provider entry (OpenID Connect IdP) | SAML/WS-Fed IdP federation entry (the outbound direction; not built) |
| Object that holds the trust when it is the IdP | n/a here | App registration with a redirect URI and secret |
| Which users are sent to the other IdP | Routing rules (here: regex on the login) | Tied to the guest's email domain |
| Matching the incoming identity to a user | IdP username expression plus "match against" plus auto-link | Guest invitation and redemption |
| Credential Okta/Entra uses to prove itself | Client secret (or key pair) | Client secret, certificate or federated credential |

---

## Configuration

### Part A: Entra as an identity provider in Okta

**1. Check the admin sign-ins first.** Before changing anything, the Okta admin sign-ins (daily admin and break-glass) were checked in private windows. No screenshot was kept.

**2. Register the Entra app.** **Entra admin center > App registrations > New registration.** Name `Lab-Okta-Federation`, platform **Web**, redirect URI Okta's callback address `https://<okta-org>/oauth2/v1/authorize/callback`. The portal no longer words the account type as "this organizational directory only". It shows **Single tenant only** with the tenant name, which is the same option.

![Register an application form](images/81-entra-app-registration-form.png)

![Account types wording](images/82-entra-account-types-wording.png)

**3. Create a client secret.** **Certificates & secrets > New client secret**, 90 days. The value is shown once. It went into a shell variable without being echoed, and was checked by length only:

```
read -s "FED_SECRET?Entra secret: "
```

```
echo ${#FED_SECRET}
```

It printed 40. Later, the same variable was copied to the clipboard to re-enter it in the Okta form:

```
printf %s "$FED_SECRET" | pbcopy
```

![Client secret created](images/83-entra-client-secret-created.png)

![Secret length check in the terminal](images/84-terminal-secret-length.png)

**4. Get the endpoints.** Opened `https://login.microsoftonline.com/<tenant-id>/v2.0/.well-known/openid-configuration` in a browser and copied the issuer, authorization endpoint, token endpoint and JWKS URI. The same document lists a userinfo endpoint (`https://graph.microsoft.com/oidc/userinfo`).

**5. Add the identity provider in Okta.** **Security > Identity Providers > Add identity provider > OpenID Connect IdP.**

| Setting | Value |
|---|---|
| Name | `Entra-Lab` |
| IdP usage | SSO only |
| Trust claims from this identity provider | Off |
| Scopes | `openid`, `profile`, `email` |
| Client ID, client secret | From `Lab-Okta-Federation` |
| Require PKCE | On |
| Issuer, authorization, token, JWKS, userinfo | From the discovery document |
| IdP username | `idpuser.email` |
| Match against | Okta Username |
| Account link policy | Automatic linking on |
| Auto-link filters | Exclude admins; include only the group `Federation-Test` |
| If no match is found | **Reject** (the form's default was Create new user, JIT) |

![General settings](images/85-okta-idp-general-settings.png)

![Client details](images/86-okta-idp-client-details.png)

![Authentication settings as first shown, with JIT as the default](images/87-okta-idp-auth-settings-defaults.png)

![Auto-link filters](images/88-okta-idp-autolink-filters.png)

After saving, Okta's summary page shows its own redirect URI. It matched the address registered in Entra in step 2.

![Summary with the redirect URI](images/90-okta-idp-summary-redirect-uri.png)

![Client details after saving](images/91-okta-idp-client-details-saved.png)

**6. Create the matching test users.** The Entra user and the Okta user must resolve to the same value. The Entra test user has its **Email** attribute set. The Okta user has the same address as its username, no admin role, and is the only member of a new group `Federation-Test`. A separate Okta user was used for the test because the break-glass admin must never be federated.

**7. Add a routing rule for that user only.** **Security > Identity Providers > Routing rules.** Rule `Route-Ava-To-Entra`: User matches **Regex on login** with an exact-match pattern for the test user's username (`^<test-user>$`), then **Use specific IdP(s)**. I removed **Okta** from the IdP list so the user is redirected without a choice. The rule sits above the Default Rule. A domain match was avoided on purpose, because the break-glass admin shares the domain.

![Routing rule form](images/93-okta-routing-rule-form.png)

![Routing rules list, rule active and above the Default Rule](images/94-okta-routing-rules-list.png)

**8. Test the sign-in.** In a new private window: Okta identifier page, enter the test user's username, redirect to Microsoft, sign in, accept the consent screen for `Lab-Okta-Federation` (first time only), return to Okta. This took several attempts; the failures are in Troubleshooting.

![Microsoft consent screen](images/95-entra-consent-screen.png)

### Part B: Okta as the identity provider for an Entra guest (not built)

**9. Feasibility check.** Before building, I read Microsoft's current documentation on SAML/WS-Fed federation for guests. What I found, and why I stopped:

- The guest's email domain is the key. <br>Microsoft says a verified domain used for this federation must be in a separate tenant from the one where federation is set up.
- A `DirectFedAuthUrl` DNS TXT record is needed when the partner's sign-in host is not within the partner's domain. Okta's address is on `okta.com`, so it would apply, and DNS control of the guest's domain would be required.
- The documentation doesn't say whether a subdomain of a domain verified in my own tenant would be accepted, and I found no source that settles it.
- A wildcard "domainless" federation exists (one per tenant). I don't know whether it routes a guest's sign-in correctly in this tenant.
- The lab has one domain, already verified in its own Entra tenant. With no second domain, the direction is blocked.

Reference: Microsoft Learn, documentation on federation with SAML/WS-Fed identity providers for guest users.

---

## Verification

The successful sign-in, read bottom to top in the Okta System Log:

| Time | Event | Result |
|---|---|---|
| 08:28:51 | Authenticate user with social login (OpenID Connect IdP) | SUCCESS |
| 08:28:51 | Evaluation of sign-on policy (Okta Dashboard, Default Rule) | CHALLENGE |
| 08:28:52 | User login to Okta; Okta account management policy evaluations (Okta Verify, Google Authenticator, Security Key or Biometric) | SUCCESS / ALLOW |
| 08:29:24 | Activate factor for user (Okta Verify) | SUCCESS (the user's first sign-in) |
| 08:29:30 | Verify user identity | SUCCESS |
| 08:29:30 to 08:29:31 | Authorization code, ID token and access token issued to the Okta Dashboard; single sign-on to the Dashboard | SUCCESS |

![Federation success in the System Log](images/102-okta-system-log-federation-success.png)

![Okta Verify enrollment, then tokens and single sign-on](images/103-okta-system-log-sso-and-okta-verify.png)

| Check | Result |
|---|---|
| Redirect URI shown by Okta matches the one registered in Entra | Yes |
| Break-glass and daily admin sign-ins before the change | Both worked |
| Admins affected by the routing rule or auto-link | Not by design: the rule matches one username and the auto-link filter excludes admins (not tested with an admin) |
| Break-glass sign-in after the change | Reported done; no screenshot kept |

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| The Entra form had no "this organizational directory only" option | Confirmed: the portal wording is now "Single tenant only - `<tenant name>`" | Chose that option |
| Okta form showed "Is not a valid URL" under Authorization, Token and JWKS endpoints, while Issuer and Userinfo were accepted | Not confirmed. The values looked right | Re-pasted the values from the discovery document; it then saved |
| The saved Issuer read `https://login.microsoftonline.com/<tenant-id>/v2.0`, with the placeholder text in it | Confirmed: copied from a template line instead of the real value | Replaced it with the real issuer |
| System Log: "Authenticate user with social login" FAILURE, "Unable to retrieve an access token for the Identity Provider"; `debugData` showed `serverStatus` 401 from the Entra token endpoint | Entra rejected Okta's client credentials at the token endpoint. Probably the secret stored in Okta; not confirmed, because the event's reason text was empty and I did not run a direct test | Re-entered the secret from the shell variable (steps in 3); the 401 did not return |
| Okta showed only "Something went wrong" | The page carries no cause | Read the System Log event instead |
| System Log: `user.authentication.auth_via_IDP` FAILURE "Unable to transform email to username", `errorMsg` "Transformed userName was empty" | Okta read an empty `email`. The Entra test user's **Email** attribute was empty, and the optional `email` claim had first been added to the wrong app registration (the Topic 4 one) | Filled in the Email attribute and added the optional ID-token claim `email` to `Lab-Okta-Federation`. Both were changed together, so I can't say which one mattered |
| Tried `idpuser.preferred_username` as the IdP username; Okta showed "Invalid username transform" | Unknown. Okta rejected the expression in that field | Did not save it; kept `idpuser.email` |
| "The user's password is expired." The Okta user's status read "Password expired. User is now in one-time password mode" and the profile offered no Set password action | The Okta user was created with must-change-password and had never signed in locally. This state stopped the federated sign-in. Inferred from the status and the working retest | Deleted and recreated the Okta user with an admin-set password and "must change" off; the sign-in then worked |

![Endpoint URL validation errors](images/89-okta-idp-endpoint-url-errors.png)

![Saved endpoints, with the placeholder issuer](images/92-okta-idp-endpoints-saved-placeholder-issuer.png)

![Token exchange failures, 07:57 to 07:58](images/96-okta-system-log-token-401.png)

![Generic error page](images/97-okta-error-something-went-wrong.png)

![Entra test user with the Email attribute empty](images/99-entra-user-email-empty.png)

![Invalid username transform](images/98-okta-idp-username-invalid-transform.png)

![Okta user in the password expired state](images/100-okta-user-password-expired.png)

![Password expired error page](images/101-okta-error-password-expired.png)

---

## Skipped, not tested, or unresolved

- **Part B (Okta as the identity provider for an Entra guest) was not built.** Blocked by the domain requirement above. The subdomain and wildcard routes were not tested.
- **The 401 at the token exchange:** cause not confirmed. I did not run a direct client-credentials test against Entra to check the secret.
- **The URL validation error** on three endpoint fields: cause not confirmed.
- **Which change fixed the empty username** (the Email attribute or the `email` optional claim) was not isolated. Removal of the stray `email` claim from the Topic 4 app registration was not confirmed.
- **`idpuser.preferred_username` was rejected** and I don't know why. It would have carried the sign-in name.
- **Final account-link settings:** Exclude admins, the `Federation-Test` group filter and "Reject" when no match is found were set as described, but the form was not screenshotted again after saving. The identity provider page in this org has no Users tab, so the link is shown only through the System Log.
- **MFA on later sign-ins** is untested. The first sign-in prompted the user to enroll Okta Verify, and the sign-on policy evaluation returned CHALLENGE. Whether a second sign-in would also be challenged after the Entra sign-in was not tried.
- **Not tested:** JIT creation (set to reject), IdP-initiated sign-in, sign-out and session behavior across Okta and Entra, claims sharing (Trust claims is off), signed authorization requests, and more than one identity provider.
- **The break-glass sign-in after the change** was reported done; I have no screenshot.
- **The Entra client secret expires** after 90 days.

---

## Takeaways

- Federation has two parts to get right: the trust (client, secret, endpoints) and the routing (who is sent there). Test with a user who cannot lock you out, and match one username, not a domain.
- The System Log separated two failure stages. A 401 from the token endpoint is a credential problem. An empty username transform is a claim problem. They look the same on the generic error page.
- In Entra the sign-in name and the Email attribute are different fields. The `email` claim needs the Email attribute filled in and the optional claim added.
- Auto-link is powerful. Exclude admins and limit it to a group, and set "if no match" to reject, because the default creates users.
- An Okta user left in the password-expired state stopped a federated sign-in here. Create test users with a password set and no forced change.
- Read the documentation for the second direction before building. A domain requirement can end it at the first step.
