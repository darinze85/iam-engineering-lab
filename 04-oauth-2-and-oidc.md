# 04 - OAuth 2.0 and OpenID Connect

**Identity providers:** Okta (custom authorization server `default`) and Microsoft Entra ID (Microsoft identity platform v2.0)

Ran the authorization code flow with PKCE by hand against Okta and then Entra, using only a browser and `curl` in a terminal: built the authorize link, signed in, checked `state`, exchanged the code for tokens, and decoded the ID and access tokens to read the claims. On Okta I also created a custom scope and a custom claim tied to it, and hit a deliberate-looking but accidental failure (`no_matching_policy`) that turned out to be a missing access policy. Client credentials worked on Entra and was refused on Okta because of a licensing gate, which is recorded as a limitation, not hidden.

Org URL, tenant ID, client IDs, user IDs, IP addresses, the admin sign-in name, authorization codes and secrets are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`, `<client-id>`, `<admin>`. No Postman was used.

---

## Concepts

- **OAuth 2.0** is a framework for *authorization*: an app gets permission to call an API on a user's behalf (or on its own behalf) without ever holding the user's password. The result is an **access token**.
- **OpenID Connect (OIDC)** is a thin layer on top of OAuth 2.0 for *authentication*: it adds an **ID token** that tells the app who signed in. The `openid` scope is what turns an OAuth request into an OIDC request.
- **Authorization server:** the service that authenticates the user, applies the rules and issues tokens. Okta calls it an authorization server (the `default` custom one here). In Entra it is the Microsoft identity platform endpoint for the tenant.
- **Client:** the app asking for tokens. A *public* client (a native or single-page app) can't keep a secret, so it uses PKCE. A *confidential* client (a back-end service) can keep a secret and authenticates with it.
- **Scopes** are the permissions the app asks for (`openid`, `email`, `finance.read`). **Claims** are the facts inside the token (`name`, `exp`, `aud`, `scp`). Scopes decide which claims and permissions are issued.
- **Access token vs ID token:** the access token is for the API (its `aud` names the API). The ID token is for the app (its `aud` is the app's own client ID). In this lab Okta's access token was addressed to `api://default` and Entra's to Microsoft Graph.
- **JWT:** both tokens are JSON Web Tokens: `header.payload.signature`, each part base64url-encoded. Decoding the payload is just a decode, not a validation. Anyone can read it. The signature is what a real API checks.
- **Authorization code flow with PKCE:**
  1. The app makes a random **code verifier** and sends only its SHA-256 hash, the **code challenge**, with the authorize request.
  2. The user signs in at the authorization server. It redirects the browser back to the app's redirect URI with a short-lived **code** and the **state** value.
  3. The app checks that `state` matches what it sent (this ties the response to its own request).
  4. The app posts the code and the original verifier to the token endpoint. The server hashes the verifier and compares it with the challenge from step 1, so a stolen code alone is useless.
  5. The server returns tokens. The `nonce` the app sent in step 1 comes back inside the ID token, tying the token to the request.
- **Client credentials flow:** no user and no browser. A service proves its own identity with a secret and gets a token for itself. It cannot ask for `openid` scopes because there is no user.
- **Access policy (Okta):** a custom authorization server issues nothing until an access policy with a matching rule exists. This is a separate layer from the app's sign-in policy.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Authorization server | Custom authorization server (`default`), issuer `https://<okta-org>/oauth2/default` | Microsoft identity platform, `https://login.microsoftonline.com/<tenant>/oauth2/v2.0/` |
| App registration | App integration (OIDC, Native or API Services) | App registration |
| Public client redirect | Sign-in redirect URI on the app | Redirect URI with the "Public client/native" platform |
| Scopes | Authorization server > Scopes | Expose an API (not built here); Microsoft Graph scopes |
| Extra claims | Authorization server > Claims | Token configuration (optional claims, not built here) |
| Rules for who gets tokens | Access policies and rules on the authorization server | No equivalent; consent, app permissions and Conditional Access |
| Client credentials | Needs the NHI Authentication Token SKU; refused in this org | Client secret plus the `.default` scope; worked |
| Access token audience in this lab | `api://default` | `https://graph.microsoft.com` |
| Token version | One format | ID token v2.0, access token v1.0 (issuer `sts.windows.net`) |

---

## Configuration

### Okta: authorization code with PKCE

**1. Find the authorization server.** **Security > API > Authorization Servers.** The org already has one called `default` with audience `api://default`. The page also shows an Add Authorization Server button, which I did not use.

![Authorization servers list](images/56-okta-authorization-servers.png)

**2. Create the app.** **Applications > Create App Integration > OIDC - OpenID Connect > Native Application**, named `Lab-OIDC-PKCE`. Grant types: **Authorization Code** only (Refresh Token and Device Authorization unticked). Client authentication: **None**, with **Require PKCE** ticked.

![App general settings](images/57-okta-oidc-app-general-settings.png)

![Client credentials section](images/59-okta-oidc-app-client-credentials.png)

**3. Redirect URI.** Sign-in redirect URI `http://localhost:8080/callback`. Nothing listens on that port, so the browser will show an error page after sign-in. That is intended: the address bar then holds the code and state, which I copy by hand. The default sign-out redirect (blacked out) contains the org ID.

![Redirect URIs](images/58-okta-oidc-app-redirect-uris.png)

**4. Assignments.** The Assignments page would not save until I chose an option under controlled access. I chose **Skip group assignment for now** and assigned Priya as an individual afterwards.

**5. Generate PKCE values in the terminal.** The org host and client ID go in as variables so they never appear in anything committed. The verifier is 64 characters and the challenge 43 (checked with `echo`).

```
export OKTA_ORG="<okta-org>"
export CLIENT_ID="<client-id>"
CODE_VERIFIER=$(openssl rand -base64 64 | tr -d '=+/\n' | cut -c1-64)
CODE_CHALLENGE=$(printf '%s' "$CODE_VERIFIER" | openssl dgst -sha256 -binary | openssl base64 -A | tr '+/' '-_' | tr -d '=')
STATE=$(openssl rand -hex 8)
NONCE=$(openssl rand -hex 8)
```

![PKCE values generated](images/65-okta-pkce-values-terminal.png)

**6. Build the authorize link.**

```
echo "https://$OKTA_ORG/oauth2/default/v1/authorize?client_id=$CLIENT_ID&response_type=code&scope=openid%20profile%20email&redirect_uri=http%3A%2F%2Flocalhost%3A8080%2Fcallback&state=$STATE&nonce=$NONCE&code_challenge=$CODE_CHALLENGE&code_challenge_method=S256"
```

**7. First attempt: denied.** Priya signed in with her passkey and the page showed "You are not allowed to access this app" even though her sign-in and MFA succeeded. See Troubleshooting. I fixed it in step 8.

![Authorization request denied](images/60-okta-authorization-request-denied.png)

![System Log: no_matching_policy](images/61-okta-system-log-no-matching-policy.png)

**8. Add an access policy and a rule.** **Security > API > Authorization Servers > default > Access Policies** was empty ("No access policies added. Policies and rules are required for clients to access this resource.").

![Access policies empty](images/62-okta-access-policies-empty.png)

Created policy `Lab-OIDC-Policy`, assigned to **All Clients** (the form's default; I did not narrow it to the one app), and rule `Allow-AuthCode-PKCE`: grant type Authorization Code, user any assigned to the app, any scopes, access token lifetime 1 hour.

![Policy created](images/63-okta-access-policy-created.png)

![Rule list](images/64-okta-access-policy-rule-list.png)

**9. Sign in again, then exchange the code.** After sign-in, Safari showed "can't connect to the server" at `localhost:8080/callback`. I copied the address bar into a variable, extracted the code and state, and compared the state before doing anything else.

```
AUTH_CODE=$(printf '%s' "$CALLBACK_URL" | sed -n 's/.*[?&]code=\([^&]*\).*/\1/p')
STATE_BACK=$(printf '%s' "$CALLBACK_URL" | sed -n 's/.*[?&]state=\([^&]*\).*/\1/p')
[ "$STATE_BACK" = "$STATE" ] && echo state matches || echo state mismatch
```

![State check](images/66-okta-state-check-matches.png)

Then the token request:

```
TOKEN_RESPONSE=$(curl -s -X POST "https://$OKTA_ORG/oauth2/default/v1/token" -H "Accept: application/json" -H "Content-Type: application/x-www-form-urlencoded" --data-urlencode "grant_type=authorization_code" --data-urlencode "client_id=$CLIENT_ID" --data-urlencode "redirect_uri=http://localhost:8080/callback" --data-urlencode "code=$AUTH_CODE" --data-urlencode "code_verifier=$CODE_VERIFIER")
```

The response (token values hidden) was `Bearer`, `expires_in` 3600, scope `email profile openid`, an access token and an ID token, and no refresh token (the Refresh Token grant was off).

![Token response shape](images/67-okta-token-response-shape.png)

**10. Decode.** A small shell function splits off the payload and base64-decodes it:

```
jwt() { echo "$1" | cut -d. -f2 | tr '_-' '/+' | awk '{ s=$0; while (length(s)%4) s=s"="; print s }' | base64 -D; echo; }
```

### Okta: custom scope and custom claim

**11. Scope.** **Authorization Servers > default > Scopes > Add Scope:** name `finance.read`, display phrase "Read finance data", user consent **Implicit**, not a default scope, not in public metadata.

![Add scope](images/69-okta-add-custom-scope.png)

![Scopes list](images/70-okta-scopes-list.png)

**12. Claim.** **Claims > Add Claim:** name `finance_role`, included in the **access token**, value type **Expression**, value `"finance-analyst"`, included only for the scope `finance.read`.

![Claim created](images/71-okta-custom-claim-created.png)

**13. Run the flow again asking for the new scope.** Same steps with `scope=openid profile email finance.read`. The decoded access token now has `finance.read` in `scp` and the `finance_role` claim.

![Decoded Okta access token](images/68-okta-access-token-with-finance-claim.png)

### Okta: client credentials (attempted, refused)

**14. Service app.** Created `Lab-OIDC-Service` as an **API Services** app with client authentication set to **Client secret**.

![Service app general tab](images/75-okta-service-app-general.png)

**15. The rule form has no Client Credentials option.** Adding a rule `Allow-ClientCreds` to `Lab-OIDC-Policy` showed Authorization Code, Device Authorization and, under Advanced, SAML 2.0 Assertion, Token Exchange, JWT Bearer, the direct-authentication grants, Implicit, Resource Owner Password and CIBA. Client Credentials was not listed anywhere. I cancelled the rule.

![Rule form without Client Credentials](images/74-okta-rule-form-no-client-credentials.png)

**16. Try the request anyway** to record what Okta says, using `read -s` so the secret never appears on screen:

```
curl -s -X POST "https://$OKTA_ORG/oauth2/default/v1/token" -u "$SVC_ID:$SVC_SECRET" -H "Accept: application/json" -H "Content-Type: application/x-www-form-urlencoded" --data-urlencode "grant_type=client_credentials" --data-urlencode "scope=finance.read"
```

Okta returned `invalid_grant`: "The NHI Authentication Tokens SKU is not enabled. Contact your Account Executive to enable the SKU to use the requested grant type or token exchange flow." Okta's access policy documentation says the Client Credentials option only appears for orgs with an NHI Authentication Token subscription purchased or renewed on or after August 14, 2026. I could not complete this flow on Okta in this org.

![SKU error](images/76-okta-client-credentials-sku-error.png)

### Entra: authorization code with PKCE and client credentials

**17. Register the app.** **Entra admin center > App registrations > New registration:** `Lab-Entra-OIDC`, single tenant, redirect URI platform **Public client/native** with `http://localhost:8080/callback`.

![App registration overview](images/77-entra-app-registration-overview.png)

**18. Authorize link.** Same PKCE values as before, against the v2.0 endpoint, scopes `openid profile email`:

```
echo "https://login.microsoftonline.com/$ENTRA_TENANT/oauth2/v2.0/authorize?client_id=$ENTRA_CLIENT&response_type=code&response_mode=query&scope=openid%20profile%20email&redirect_uri=http%3A%2F%2Flocalhost%3A8080%2Fcallback&state=$STATE&nonce=$NONCE&code_challenge=$CODE_CHALLENGE&code_challenge_method=S256"
```

**19. Sign in with the account's UPN.** A consent screen followed: "View your basic profile" and "Maintain access to data you have given it access to". Accepting it sent the browser to the same "can't connect" page with the code in the address bar.

![Consent screen](images/78-entra-consent-screen.png)

**20. Exchange.** Posted to `https://login.microsoftonline.com/$ENTRA_TENANT/oauth2/v2.0/token` with `grant_type=authorization_code`, the client ID, the same redirect URI, the code and the original verifier. Entra returned an access token and an ID token and no refresh token.

![State check and exchange](images/79-entra-state-check-and-exchange.png)

**21. Decode the ID token.**

![Decoded Entra ID token](images/80-entra-id-token-decoded.png)

**22. Client credentials.** Created a client secret on the app (**Certificates & secrets > New client secret**), read it into the terminal with `read -s`, and requested `https://graph.microsoft.com/.default` as the app itself:

```
curl -s -X POST "https://login.microsoftonline.com/$ENTRA_TENANT/oauth2/v2.0/token" -H "Content-Type: application/x-www-form-urlencoded" --data-urlencode "grant_type=client_credentials" --data-urlencode "client_id=$ENTRA_CLIENT" --data-urlencode "client_secret=$ENTRA_SECRET" --data-urlencode "scope=https://graph.microsoft.com/.default"
```

---

## Verification

### Okta ID token (authorization code + PKCE)

| Claim | Value | Meaning |
|---|---|---|
| `name`, `email`, `preferred_username` | Priya Nair, `priya.nair@example.com` | Who signed in |
| `sub` | Okta user ID | Stable user identifier |
| `iss` | `https://<okta-org>/oauth2/default` | Who issued it |
| `aud` | the app's client ID | Who it is for (the app) |
| `nonce` | matched the `$NONCE` I sent | The token answers my request |
| `amr` | `["pop"]` | Authentication method (a passkey sign-in) |
| `auth_time`, `iat`, `exp` | `exp` is `iat` + 3600 s | Lifetime 1 hour |

### Okta access token

| Claim | Value | Meaning |
|---|---|---|
| `aud` | `api://default` | Who it is for (the API) |
| `scp` | `email`, `profile`, `openid` (later also `finance.read`) | Granted scopes |
| `cid` | the app's client ID | Which app asked |
| `uid` | Okta user ID | Which user |
| `sub` | `priya.nair@example.com` | The username (the ID token's `sub` was the user ID; not investigated) |
| `finance_role` | `finance-analyst` | Custom claim, present in the run that requested `finance.read` |

### Entra ID token

| Claim | Value | Meaning |
|---|---|---|
| `aud` | the app's client ID | Who it is for |
| `iss` | `https://login.microsoftonline.com/<tenant>/v2.0` | Issuer |
| `nonce` | matched the one I sent | Request tie-back |
| `name`, `email`, `preferred_username` | the signed-in user | Identity |
| `oid`, `tid`, `sub` | directory object ID, tenant ID, an opaque subject | Identifiers |
| `ver` | `2.0` | Token version |
| `exp` | `iat` + 3900 s | Lifetime 65 minutes |

No `amr` or `auth_time` appeared in the ID token.

### Entra access token (user flow)

`aud` was Microsoft Graph (`00000003-0000-0000-c000-000000000000`), `iss` was `https://sts.windows.net/<tenant>/` with `ver` 1.0, `scp` was `email openid profile`, `amr` was `["pwd"]`, `idtyp` was `user`, and `exp` was about 4,900 seconds after `iat`. The token also carried the user's sign-in name, object ID and the client's IP address (all kept out of this repo).

### Entra client credentials

The response held only an access token (`expires_in` 3599): no ID token and no refresh token. `aud` was `https://graph.microsoft.com`, `idtyp` was `app`, `appidacr` was `1` (secret authentication, versus `0` for the public client in the user flow), and `sub` equalled `oid` (the app's service principal). There was no `scp` and no `roles` claim, because I never granted the app any application permissions. The token is valid but authorizes nothing.

### Side-by-side

| | Okta | Entra |
|---|---|---|
| Refresh token | none (grant off) | none (consent screen mentioned it; not issued) |
| ID token lifetime | 3600 s | 3900 s |
| Access token audience | `api://default` | Microsoft Graph |
| Client credentials | refused (SKU) | issued, no permissions |

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| App Assignments page would not save | No option chosen under controlled access | Chose "Skip group assignment for now", then assigned the user afterwards |
| Sign-in and MFA succeeded but the page said "You are not allowed to access this app"; System Log showed `OAuth2 authorization request FAILURE: no_matching_policy` | The authorization server had no access policy (confirmed: the Access Policies tab was empty) | Created a policy and a rule for the Authorization Code grant |
| Browser shows "can't connect" after sign-in | Nothing listens on `localhost:8080`; expected | Read the code and state from the address bar |
| `state mismatch` on the Okta redo | Unresolved. The stored `CALLBACK_URL` held a different state than `$STATE` | Re-ran the whole flow cleanly; state matched |
| Okta Client Credentials option missing, then `invalid_grant` (NHI SKU not enabled) | Licensing; Okta's docs tie the option to an NHI Authentication Token subscription | Not available in this org; done on Entra instead |
| Okta `invalid_client` "Invalid value for 'client_id'" | Confirmed: `$SVC_ID` held the text of a later command, because a `read` consumed the next pasted line instead of the ID | Ran one `read` at a time and checked the variable's length |
| Entra "This username may be incorrect" | The email address was typed, but the account's sign-in name (UPN) is the one on the tenant's initial domain | Signed in with the UPN |
| Entra `AADSTS70008` code "expired due to inactivity" | Unexplained. About two minutes passed between sign-in and exchange | Repeated the exchange immediately after sign-in |
| Entra `state mismatch` using `pbpaste` | Confirmed: the clipboard held my own pasted command, not the URL (the stored variable was 839 characters and began with the command text) | Defined a function `exch` first, then ran only `exch` after copying the URL |
| `zsh: bad pattern: [200~printf` | A terminal paste artifact at the start of a line | Re-ran the command |

The Okta state mismatch: the value I generated, then the value stored from the callback, and the grep that showed only one `state=` in the stored URL.

![State values differ](images/72-okta-state-mismatch-values.png)

![Stored callback URL state](images/73-okta-callback-url-state-grep.png)

---

## Skipped, not tested, or unresolved

- **Okta client credentials** was not completed: the grant type is not offered in this org and the token endpoint returned the SKU error.
- **Signature validation was not done.** I decoded tokens; I did not fetch the signing keys or verify a signature, and no resource server consumed the tokens.
- **No refresh tokens.** The Okta app has the grant off; Entra did not return one. `offline_access` was not requested. The consent line "maintain access to data" is unexplained.
- **Failure tests dropped:** wrong redirect URI, wrong scope and wrong `code_verifier` (expected `invalid_grant`) were not run. The failures documented above happened on their own.
- **The `finance_role` claim was only tested positively.** I did not request a token without `finance.read` after creating the claim, so its exclusion is not proven.
- **The access policy is assigned to All Clients**, not the one app.
- **Okta `sub` differs** between the ID token (user ID) and the access token (username). Observed, not investigated.
- **Okta `state` mismatch cause** is unresolved (see Troubleshooting). The Entra `AADSTS70008` cause is unresolved.
- **Entra side not built:** custom scopes (Expose an API), optional claims, application permissions (`roles`), admin consent and Conditional Access.
- **A custom authorization server was not created.** I used the existing `default`.
- **Postman was not used.** All requests were `curl` in zsh on a Mac.

---

## Takeaways

- OAuth is authorization and OIDC is authentication. The ID token is for the app and the access token is for the API, and their `aud` values show it.
- On Okta, a working app and a signed-in user are not enough. The authorization server needs an access policy and a rule, and `no_matching_policy` in the System Log is the clue.
- Check `state` before using a code, and check `nonce` in the ID token. Both took one line.
- Decoding a token is not validating it.
- Scopes are requests and claims are results. A custom claim can be tied to a custom scope, so it appears only when the scope is requested.
- Client credentials tokens have no user and carry app permissions in `roles`, not scopes in `scp`. An Entra token with no `roles` is valid but grants nothing.
- Entra gave different token shapes from one sign-in: v2.0 ID token, v1.0 access token for Graph.
- Read the error text exactly. Several failures here were my own variable mistakes and were found by printing the variable, not by guessing.
