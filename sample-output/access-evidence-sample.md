> Sample output. Every sign-in name was replaced with `user-NN` labels in order of first appearance, so the same label means the same account throughout. Okta org and Entra tenant are placeholders.

# Access evidence report

Generated: 2026-12-22 19:16 UTC. Run by: the lab administrator. Read-only: the scripts that produced the data make GET requests and Get-* cmdlets only.

## Summary

| Check | Okta (`<okta-org>`) | Entra (`<tenant>`) |
|---|---|---|
| Accounts in scope | 9 (plus 1 deprovisioned) | 20 (2 guests, 1 disabled) |
| No MFA enrolled or registered | 2 | 17 |
| Stale (threshold: 30 days Okta, 30 days Entra) | 2 | 14 |
| Admin or role assignments | not collected | 20 (active and eligible) |

## Privileged access

### Okta admin roles

_Not collected. The Read-only Administrator token was refused when reading role assignments (HTTP 403, E0000006). Use the Okta Admin Console (Security > Administrators) for this list._

### Entra directory roles

| Principal | Role | Kind |
|---|---|---|
| user-01 | Global Administrator | Active (permanent assignment) |
| user-02 | Agent ID Administrator | Active (permanent assignment) |
| user-02 | Agent ID Developer | Active (permanent assignment) |
| user-02 | Agent Registry Administrator | Active (permanent assignment) |
| user-02 | AI Administrator | Active (permanent assignment) |
| user-02 | AI Reader | Active (permanent assignment) |
| user-02 | Application Administrator | Active (permanent assignment) |
| user-02 | Application Developer | Active (permanent assignment) |
| user-02 | Attribute Assignment Administrator | Active (permanent assignment) |
| user-02 | Attribute Definition Administrator | Active (permanent assignment) |
| user-02 | Cloud Device Administrator | Active (permanent assignment) |
| user-02 | Helpdesk Administrator | Eligible (PIM) |
| user-03 | Attribute Assignment Administrator | Active (permanent assignment) |
| user-03 | Attribute Definition Administrator | Active (permanent assignment) |
| user-03 | Cloud Device Administrator | Active (permanent assignment) |
| user-03 | Global Administrator | Active (permanent assignment) |
| user-03 | Purview Workload Content Writer | Active (permanent assignment) |
| Microsoft Office 365 Portal (servicePrincipal) |  | Active (permanent assignment) |
| Microsoft Office 365 Portal (servicePrincipal) |  | Active (permanent assignment) |
| Microsoft.Azure.SyncFabric (servicePrincipal) | Directory Readers | Active (permanent assignment) |

## Exceptions

### Okta: no active MFA factor

| Login | Status |
|---|---|
| user-04 | PROVISIONED |
| user-05 | RECOVERY |

### Entra: not MFA registered

| UserPrincipalName | UserType | IsAdmin |
|---|---|---|
| user-06 | member | False |
| user-07 | member | False |
| user-01 | member | True |
| user-08 | guest | False |
| user-09 | member | False |
| user-10 | guest | False |
| user-11 | member | False |
| user-12 | member | False |
| user-13 | member | False |
| user-14 | member | False |
| user-15 | member | False |
| user-16 | member | False |
| user-17 | member | False |
| user-18 | member | False |
| user-19 | member | False |
| user-20 | member | False |
| user-21 | member | False |

### Okta: stale accounts

| Login | Status | LastLogin | Reason |
|---|---|---|---|
| user-04 | PROVISIONED |  | No sign-in recorded |
| user-05 | RECOVERY |  | No sign-in recorded |

### Entra: stale accounts

| UserPrincipalName | UserType | AccountEnabled | LatestSignIn | Reason |
|---|---|---|---|---|
| user-07 | Member | True |  | No sign-in recorded |
| user-09 | Member | True |  | No sign-in recorded |
| user-11 | Member | True |  | No sign-in recorded |
| user-12 | Member | True |  | No sign-in recorded |
| user-13 | Member | True |  | No sign-in recorded |
| user-14 | Member | True |  | No sign-in recorded |
| user-15 | Member | True |  | No sign-in recorded |
| user-16 | Member | True |  | No sign-in recorded |
| user-17 | Member | True |  | No sign-in recorded |
| user-18 | Member | True |  | No sign-in recorded |
| user-19 | Member | True |  | No sign-in recorded |
| user-20 | Member | True |  | No sign-in recorded |
| user-21 | Member | True |  | No sign-in recorded |
| user-22 | Member | False |  | No sign-in recorded |

### Entra: guest accounts

| UserPrincipalName | AccountEnabled | Groups |
|---|---|---|
| user-08 | True | UG-Guests-Partners |
| user-10 | True | SG-Lab-Finance-Data |

## Sources and permissions

- Okta: API token created by a Read-only Administrator, so the token has that role's permissions. Endpoints: users, a user's groups, a user's factors, and a user's roles when the token is allowed to read them.
- Entra: delegated Microsoft Graph sign-in as the lab admin with scopes User.Read.All, Group.Read.All, AuditLog.Read.All, RoleManagement.Read.Directory.

## Limits of this evidence

- A point-in-time snapshot. It shows nothing about changes between runs.
- Okta factors are read per user from the factors endpoint. Whether every authenticator type appears there was not checked against the console.
- Entra sign-in activity is updated with a delay, and "no sign-in recorded" is not proof of never.
- Break-glass accounts are expected to be stale. They are listed, not excluded.
- Lab scale: made-up users, not a production population.

