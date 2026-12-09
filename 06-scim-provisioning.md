# 06 - SCIM provisioning

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID, both acting as SCIM clients against a test endpoint that runs on my Mac and is reachable through a Cloudflare named tunnel.

Set up SCIM 2.0 provisioning from **both** Okta and Entra to the same endpoint, then read the requests each one sent. Tested on both: user create, user update, user disable, and a group with members. The endpoint is a small Python script that **Claude wrote and I ran**; I did not write it, and it is not an open-source product. It is in [`scripts/scim_test_server.py`](scripts/scim_test_server.py).

Org URL, tenant name, test user addresses, the tunnel hostname and ID, tokens and IP addresses are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`, `<test-user>`, `<scim-host>`.

---

## Concepts

- **SCIM 2.0** is a REST standard for moving user and group records between systems. The **identity provider is the client** and the **application (or the endpoint here) is the server**.
- **What the client calls:** `GET` with a filter (does this user already exist?), `POST /Users` (create), `PUT` or `PATCH /Users/<id>` (update), `PATCH` with `active` set to false (disable), and `POST /Groups` plus a `PATCH` to add or remove members.
- **Disable is not delete.** Both providers disable by setting `active` to false. Neither sent a `DELETE` in this lab.
- **Auth:** a bearer token in the `Authorization` header. The endpoint answers `401` without it.
- **Why a test endpoint:** I have no real SaaS app that accepts SCIM, so the endpoint logs every request body. That is what makes the two providers comparable.
- **Why a tunnel:** both providers call from the internet, so a server on `127.0.0.1` is unreachable until something publishes it over HTTPS.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| App type used | Catalog app "SCIM 2.0 Test App (Header Auth)" (a custom SCIM app cannot be created through Create App Integration) | Non-gallery enterprise application |
| Connection form | Base URL, API Token, Import Groups | Tenant URL, secret token, authentication method |
| Token handling | Sent exactly as typed, so the box needs `Bearer <token>` | Adds `Bearer` itself, so the box takes the bare token |
| Who gets provisioned | Users assigned to the app, directly or through an assigned group | Users and groups assigned to the app |
| How it ran here | Triggered by assignment and profile changes | Provision on demand only; the automatic cycle was never turned on |

---

## Configuration

**12 steps.**

### Step 1 - Check admin sign-ins and Okta SCIM availability

Signed in to the Okta org and the Entra admin center as admins. In Okta, searched **Applications > Applications > Browse App Catalog** for SCIM and found the "SCIM 2.0 Test App (Header Auth)" entry.

![Okta catalog page for the SCIM test app](images/104-okta-scim-catalog-page.png)

### Step 2 - Run the SCIM test endpoint on the Mac

Created a token file and a log folder, then started the script from the folder holding it. It listens on `127.0.0.1:8080`, base path `/scim/v2`.

```
mkdir -p ~/scim-lab
openssl rand -hex 24 > ~/.scim_token
chmod 600 ~/.scim_token
python3 scim_test_server.py
```

From a second Terminal window, checked it locally (curl command 1 below). It returned an empty user list.

### Step 3 - Make the endpoint reachable over HTTPS

First tried a Cloudflare **quick tunnel** (`trycloudflare.com`). It worked at first, then its address stopped resolving while the process was still running, and restarting it returned `429`. Replaced it with a **named tunnel** `scim-lab` and one `CNAME` record for `<scim-host>` on a domain I own in Cloudflare. The existing website records were not touched.

```
cloudflared tunnel login
cloudflared tunnel create scim-lab
cloudflared tunnel route dns scim-lab <scim-host>
cloudflared tunnel run --url http://127.0.0.1:8080 scim-lab
```

`route dns` failed the first time because the tunnel did not exist yet; `create` has to come first.

### Step 4 - Test the endpoint through the public address

Called it with and without the token (curl commands 3 and 4). With the token: `200` and an empty list. Without: `401`. One earlier attempt returned `502`, which turned out to be the script not running; restarting it fixed it. I do not know why it had stopped.

### Step 5 - Create the Okta SCIM app and test the connection

Added the catalog app. Under **Provisioning > Integration > Configure API Integration**, entered the Base URL and the token, ticked **Import Groups**, then **Test API Credentials**. It failed with "Error authenticating: null" three times (see Troubleshooting), then passed once the token box held `Bearer <token>`.

![Okta test connection verified](images/105-okta-scim-test-connection-verified.png)

Under **Provisioning > To App**, turned on **Create Users**, **Update User Attributes** and **Deactivate Users**. Sync Password stayed off.

### Step 6 - Okta: create, then update (Maya Chen)

Assigned one test user to the app. The log showed a `GET` with a filter, then a `POST /Users`. Then changed her last name in Okta and saw a `GET` of her record followed by a **full `PUT`**.

### Step 7 - Okta: groups

I had assigned the group `UG-Employees` to the app on the **Assignments** tab, which provisions every member of the group as a user. That pulled in two more test users I had not meant to provision. Then used **Push Groups** to push the group itself: the log showed `POST /Groups` with members, then a `PATCH` to add them.

![UG-Employees assigned to the Okta app](images/106-okta-group-assigned-to-scim-app.png)

### Step 8 - Okta: remove a user from the group, which disables the user

Removed one test user (Omar) from `UG-Employees`. The log showed `PATCH /Users/<id>` with `replace` and `{"active": false}`. The endpoint then showed him inactive.

### Step 9 - Entra: non-gallery app and test connection

In **Enterprise applications > New application > Create your own application**, chose the non-gallery option and named it `Lab-SCIM-Entra`. Under **Provisioning**, picked **Bearer authentication**, entered the tenant URL and the bare token, and selected **Test connection**. It succeeded.

![Entra provisioning configuration and successful test](images/107-entra-provisioning-bearer-test-connection.png)

### Step 10 - Entra: attribute mappings, then provision a user on demand (Ava)

Reviewed the default user mappings (`userName` from `userPrincipalName` is the matching attribute).

![Entra attribute mappings](images/108-entra-scim-attribute-mappings.png)

Assigned the test user under **Users and groups**, then used **Provision on demand** to create her.

![Entra user assigned](images/109-entra-user-assigned-to-scim-app.png)
![On-demand create](images/110-entra-on-demand-user-created.png)

### Step 11 - Entra: update, disable, group and membership

- **Update:** changed her job title in Entra and ran on demand again. The log showed one `PATCH` with `Replace` on `title`.

![On-demand update](images/111-entra-on-demand-title-updated.png)

- **Group:** created `Lab-SCIM-Test` with her as a member and assigned it to the app. On demand with the group created it (`POST /Groups` with `members: []`).

![On-demand group](images/112-entra-on-demand-group-created.png)

- Membership only went out after choosing **View members only** and selecting her. Before that the result was `RedundantExport` (nothing to change).

![Provision on demand, members only](images/113-entra-provision-on-demand-view-members.png)
![Member added](images/114-entra-group-member-added.png)

- **Disable:** removed her direct assignment and removed her from the group, then ran on demand. The log showed `PATCH` with `Replace` on `active`.

![On-demand disable](images/115-entra-on-demand-user-disabled.png)

### Step 12 - Compare and record what failed

See the next two sections.

---

## Verification

What each provider sent, read from `~/scim-lab/requests.log`:

| | Okta | Entra |
|---|---|---|
| Connection test | `GET /Users?startIndex=1&count=2` (and `GET /Groups?startIndex=1&count=100` with Import Groups ticked) | `GET /Users?filter=userName eq "<random GUID>"` |
| Create | `GET` with a filter, then `POST /Users`. Body includes `password`, `groups: []`, `locale`, and `externalId` = the Okta user ID | `GET` with a filter, then `POST /Users`. No password. Includes the enterprise `department` extension and `externalId` = mail nickname |
| Update | `GET` the user, then a full `PUT` | `PATCH` with one operation: `Replace`, path `title` |
| Disable | `PATCH`, `replace`, `{"active": false}` as a JSON boolean, no path | `PATCH`, `Replace`, path `active`, value `"False"` as a **string** with a capital F |
| Group | `POST /Groups` with members, then `PATCH` `add` with email in `display` | `POST /Groups` with `members: []`, then a separate `PATCH` `Add` with IDs only |

Entra's string `"False"` matters: a strict SCIM server has to accept both the boolean and the string, and my endpoint converts the string.

## curl commands used

Every request below was run in a second Terminal window while the endpoint and tunnel ran in others. The token is read from the file so it never appears in the command.

| # | Command | What it does |
|---|---|---|
| 1 | `curl -s -H "Authorization: Bearer $(cat ~/.scim_token)" http://127.0.0.1:8080/scim/v2/Users` | Lists users on the local endpoint with the token. Proves the script runs and accepts the token. Returned an empty list at first. |
| 2 | `curl -s http://127.0.0.1:20241/quicktunnel` | Asks the quick tunnel's local metrics port for its public hostname. Only used while on the quick tunnel. |
| 3 | `curl -s -H "Authorization: Bearer $(cat ~/.scim_token)" https://<scim-host>/scim/v2/Users` | Same list request, but through the public HTTPS address. Proves the tunnel and the token both work. |
| 4 | `curl -s -i https://<scim-host>/scim/v2/Users` | Same request with no token, and `-i` to show the response headers. Expected `401 Unauthorized`, which proves the token is enforced. |
| 5 | `curl -s -o /dev/null -w "%{http_code}\n" -H "Authorization: Bearer $(cat ~/.scim_token)" <url>/scim/v2/Users` | Throws away the body and prints only the HTTP status code. `200` is healthy; `000` means curl never got a response (host unresolvable or unreachable). Used to tell "server down" from "tunnel down". |
| 6 | `curl -sS -o /dev/null <url>/scim/v2/Users` | Silent except for errors (`-S`). Printed `Could not resolve host` for the dead quick-tunnel address. |
| 7 | `curl -sS -H "Authorization: Bearer $(cat ~/.scim_token)" https://<scim-host>/scim/v2/Users` and `curl -sS -i https://<scim-host>/scim/v2/Users` | Same checks against the named tunnel. A `502` here meant Cloudflare reached my Mac but nothing was answering on port 8080. |
| 8 | `curl -s -H "Authorization: Bearer $(cat ~/.scim_token)" http://127.0.0.1:8080/scim/v2/Users/<id> \| grep -o '"active": [a-z]*'` | Reads one user straight from the endpoint and prints only the `active` value. Showed `false` for the disabled Okta user. |
| 9 | `curl -s -H "Authorization: Bearer $(cat ~/.scim_token)" http://127.0.0.1:8080/scim/v2/Groups/<id> \| grep -o '"display": "[^"]*"'` | Reads one group and prints only the member display names. Showed the disabled user was **still listed** as a member. |

Flags: `-s` silent (no progress bar), `-S` still show errors, `-i` include response headers, `-o /dev/null` discard the body, `-w` print a format string after the transfer, `-H` add a header.

Other commands used to read the evidence, not curl: `tail -n 15 ~/scim-lab/requests.log` (last requests), `grep -A1 "Groups" ~/scim-lab/requests.log` and `grep -E "^--- .* (POST|PUT|PATCH|DELETE) " ~/scim-lab/requests.log` (only the requests that change something).

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Okta "Error authenticating: null" with an empty API Token box | Not confirmed; the box was empty | Filled in the token |
| Same error with the token pasted, and nothing in the request log | Quick-tunnel address was later found unresolvable (`Could not resolve host`). I do not know it was dead at that exact moment | Moved to a named tunnel |
| Okta request logged `auth=FAILED`, the next one nine seconds later `auth=ok` | Fits the token having been entered without `Bearer` (unproven: the script does not log the `Authorization` header) | Entered `Bearer <token>` |
| Quick tunnel restart returned `429` | Not confirmed | Named tunnel on a domain I own |
| `cloudflared tunnel route dns` said the tunnel was not found | Tunnel had not been created | Ran `create` first |
| `502` from the public address | Nothing was answering on port 8080; cause of the stop unknown | Restarted `python3 scim_test_server.py` |
| Okta provisioned two users I had not planned on | Assigning a group on the Assignments tab provisions all its members | Left it as is; recorded here |
| Entra group on demand created the group but sent no members | Membership only goes out with **View members only** and members selected | Selected the member and ran again |
| Entra on demand returned `RedundantExport` | The target already matched the source | Changed something first, or chose the right scope |

## Skipped, not tested, or unresolved

- **Okta sends a `password`** in the create and `PUT` bodies even though Sync Password was off. Cause unknown. The endpoint logs request bodies, so the Okta-generated passwords were written to a log file on my Mac. That log is not in this repo, and none of the log excerpts above include those fields.
- **No member-removal request** was seen after Okta deprovisioned a user, and the endpoint still listed him in the group. I do not know why.
- **Entra group-member removal** was not tested on its own. My disable test took the user out of the direct assignment and the group at the same time.
- Not tested: Entra's automatic sync cycle, Okta's inbound import, `DELETE`, and deactivating an Okta user directly.
- Okta's attribute mappings were not examined.
- The endpoint is my test script, not a real application, so nothing here shows how a production SaaS app behaves.
- Nothing here is a compliance claim. It is evidence that supports account lifecycle controls (NIST AC-2, SOC 2 CC6.2), not certification.

## Takeaways

- SCIM is the same idea on both sides, but the requests differ: Okta sends whole records (`PUT`), Entra sends single-attribute `PATCH` operations.
- Disable arrives as `active: false` in two different encodings. A SCIM server has to handle both.
- Assigning a group to an Okta app provisions its members; pushing a group only sends the group object. They are different tabs and different effects.
- The tunnel was the most fragile part of the lab. A free quick tunnel is fine for a quick curl, not for a provider that calls back later.
- Reading the request log answered more than the portals did. Both portals said "success" for things that behaved differently underneath.
