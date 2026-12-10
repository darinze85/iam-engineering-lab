# 08 - RBAC and group-based access

**Identity providers:** Okta (Integrator Free Plan org) and Microsoft Entra ID.

Built a small role model (Employee, Finance, IT, Contractor) as groups, assigned apps to the groups, and tested what a Finance user and a Contractor can see. In **Okta**: group rules driven by the custom `workerType` attribute and the department rules from Topic 7, three bookmark apps, and dashboard tests with two test users. In **Entra**: a dynamic group on department, an existing dynamic IT group reused from the Entra identity lab, and a group assigned to an enterprise application.

Org URL, tenant name, admin names and IDs are blacked out in the screenshots or left out. Placeholders: `<okta-org>`, `<tenant>`. All users are made up. No scripts were used in this topic.

---

## Concepts

- **RBAC** gives access through a role, not person by person. Role, then group, then app assignment. A joiner, mover or leaver (Topic 7) changes the profile, the rules change the groups, and the access follows.
- **Least privilege:** each role gets only what it needs. The Contractor role is the test case: it reaches the Intranet and nothing else.
- **Okta group rules** add and remove members from a profile attribute. They manage only the members they added themselves. A user who was added to a group by hand stays in it.
- **Entra dynamic groups** evaluate a rule on user properties in the background and need Entra P1 (included in the E5 trial). They can read `accountEnabled`, so a disabled account can be excluded.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| Rule-based groups | Group rules, applied right after a profile change | Dynamic groups, processed in the background |
| What the rule reads | A profile attribute, including a custom one (`workerType`) | A user property (`department`, `accountEnabled`) |
| Case sensitivity | Matched exactly: `employee` did not match `Employee` | Not tested |
| Rule vs manual membership | A rule does not remove a manual member | Not tested |
| App access | Assign a group to the app; the user's dashboard shows only assigned apps | Assign a group to the enterprise app; Assignment required was Yes |
| Seeing why a user is or isn't a member | Groups tab shows "Managed by rule" or "Manually managed" | Validate Rules shows which condition passed or failed |

### Role model

| Role | Group | Gets |
|---|---|---|
| Employee | `UG-Employees` | Intranet |
| Finance | `UG-Finance` | Intranet and Finance portal |
| IT | `UG-IT` | Intranet and IT tools |
| Contractor | `UG-Contractors` | Intranet only |

---

## Configuration

**9 steps.** Steps 1 to 6 are Okta, steps 7 and 8 are Entra, step 9 is the comparison.

### Step 1 - Check what exists

Listed the Okta users (**Directory > People**). Nine users, with the 10-active-user limit of the plan in mind. Sam Okafor was the only Contractor and became the test user. Omar Haddad, in `UG-Finance`, became the Finance test user.

### Step 2 - Contractor group rule

Created `Rule-WorkerType-Contractor` (**Directory > Groups > Rules**): `workerType` equals `Contractor`, assign to `UG-Contractors`, then activated it. The rule only got exercised in Step 6, because Sam was already a manual member of the group (see Troubleshooting).

### Step 3 - Three bookmark apps

Created `App-Intranet`, `App-Finance-Portal` and `App-IT-Tools` from the Bookmark App catalog entry (**Applications > Browse App Catalog**), with made-up URLs on `example.com`. A bookmark app is only a dashboard tile that opens a URL, with no SSO, which is enough to test assignment.

### Step 4 - Assign groups to the apps

| App | Groups |
|---|---|
| `App-Intranet` | `UG-Employees`, `UG-Contractors`, `UG-Finance`, `UG-IT` |
| `App-Finance-Portal` | `UG-Finance` |
| `App-IT-Tools` | `UG-IT` |

`UG-Finance` and `UG-IT` were added to the Intranet after I realized Omar was only in `UG-Finance` (see Troubleshooting).

![App-Intranet assignments tab: UG-Employees and UG-Contractors](images/142-okta-intranet-group-assignments.png)

The screenshot was taken before `UG-Finance` and `UG-IT` were added.

### Step 5 - Compare dashboards

In a private window, signed in as each user. Omar (Finance) saw `App-Finance-Portal` and `App-Intranet`, and not `App-IT-Tools`. Sam (Contractor) saw `App-Intranet` only.

![Finance user's dashboard](images/143-okta-finance-user-dashboard.png)

![Contractor's dashboard](images/144-okta-contractor-dashboard.png)

### Step 6 - Change Sam's role

I added `Rule-WorkerType-Employee` first (`workerType` equals the employee value, assign to `UG-Employees`), then changed Sam's `workerType` from Contractor to the employee value.

The first attempt did not match: the rule had lowercase `employee` and Sam's value was capitalized.

![The Employee rule with the lowercase value](images/147-okta-employee-rule-case-mismatch.png)

After I changed the rule's value to match, Sam was added to `UG-Employees`, marked **Managed by Rule-WorkerType-Employee**. But `UG-Contractors` was still listed, marked **Manually managed**:

![Sam in UG-Employees by rule and UG-Contractors by hand](images/145-okta-contractor-manual-and-rule-groups.png)

I removed the manual `UG-Contractors` membership, then set `workerType` back to Contractor. The Groups tab then showed `UG-Contractors` marked **Managed by Rule-WorkerType-Contractor**, and `UG-Employees` was gone:

![Sam back in UG-Contractors, managed by the rule](images/146-okta-contractor-rule-managed-group.png)

That shows the rules both adding and removing a member. I did not check the Okta System Log for these group changes.

### Step 7 - Entra dynamic groups

Created `UG-Dyn-Finance` (**Groups > New group**, Security, Dynamic User) with the rule:

```
(user.department -eq "Finance") -and (user.accountEnabled -eq true)
```

The group's members were Tessa Moreno plus two dummy accounts from earlier labs (Grace Kim and Henry Walsh; I did not open their profiles). Victor Hale, whose department is Finance but whose account was disabled in Topic 7, was not a member.

![UG-Dyn-Finance members](images/149-entra-finance-dynamic-group-members.png)

**Validate Rules** on the group confirmed the reason: Victor's `department = "Finance"` passed and `accountEnabled = "false"` failed.

![Validate Rules for the disabled user](images/150-entra-validate-rules-disabled-user.png)

For the IT role I reused an existing dynamic group from the Entra identity lab, `UG-Dept-IT`, with the rule `(user.department -eq "IT")`. I did not review its members, and the rule has no `accountEnabled` condition, so a disabled IT user would still be a member. I did not use `DG-Windows-Corporate`: the `DG-` prefix in my lab means a device group, and I did not read its rule.

![The reused IT group's rule](images/148-entra-it-dynamic-rule.png)

### Step 8 - Assign a group to an enterprise app

Created `App-Finance-Portal` (**Enterprise apps > New application > Create your own application**, non-gallery) and assigned `UG-Dyn-Finance` under **Users and groups**. **Assignment required?** was `Yes` (it was already set on my app; I did not change it).

![Group assigned to the enterprise app](images/151-entra-app-group-assignment.png)

I did not sign in to the app as an Entra user.

### Step 9 - Compare Okta and Entra and record what failed

See the comparison table in Concepts and the sections below.

---

## Verification

| Check | Result |
|---|---|
| Okta: Finance user sees Finance portal and Intranet, not IT tools | Yes (dashboard) |
| Okta: Contractor sees the Intranet only | Yes (dashboard) |
| Okta: `workerType` rule adds a member to a group | Yes, marked "Managed by" the rule |
| Okta: the rule removes the member when `workerType` changes | Yes, `UG-Employees` was removed when Sam went back to Contractor |
| Okta: a rule removes a manual member | **No.** The manual `UG-Contractors` membership stayed until I removed it |
| Entra: dynamic group includes the Finance user | Yes (Tessa) |
| Entra: disabled Finance user is excluded | Yes, confirmed with Validate Rules |
| Entra: group assigned to the app | Yes (assignment list) |
| Okta System Log for the group changes | Not checked |
| Sign-in to the Entra app as a group member | Not tested |

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| The Employee rule did not add Sam to `UG-Employees` | The rule had lowercase `employee` and Sam's `workerType` was capitalized. Rules match exactly. Confirmed by comparing both values | Changed the rule's value to match |
| Sam was in `UG-Employees` and `UG-Contractors` at the same time | His `UG-Contractors` membership was manual, so the rules never touched it | Removed the manual membership, then set `workerType` back to Contractor so the Contractor rule added him |
| The Contractor rule had not been tested | Sam was already a manual member, so the rule had nothing to do | Re-tested after removing the manual membership |
| The Finance user would not have seen the Intranet | `App-Intranet` was assigned to `UG-Employees` and `UG-Contractors`, and Omar was only in `UG-Finance`. I had assumed everyone was also in `UG-Employees`. Caught from his group membership before the test, so the dashboard never showed the gap | Assigned `UG-Finance` and `UG-IT` to the Intranet as well |
| Wrong group proposed for the Entra role | `DG-Windows-Corporate` is a device group by its name, and I did not read its rule | Created `UG-Dyn-Finance` and reused `UG-Dept-IT` |
| A disabled Finance user was not in the dynamic group | The rule requires `accountEnabled` true. Confirmed with Validate Rules | None needed |

---

## Skipped, not tested, or unresolved

- Dashboard visibility is not enforcement. The bookmark URLs are made up, so I did not test whether the Contractor can open the Finance portal's URL directly.
- I did not check the Okta System Log for the group add and remove events.
- Entra: no user signed in to the enterprise app. The result rests on the assignment list and Assignment required being Yes.
- Entra: I did not build an IT tools app or test an Entra Contractor group. The IT group was reused, and I did not review its members.
- I did not open the dummy accounts in the Entra Finance group, so I have not seen their department values myself.
- Entra: rule vs manual membership behavior was not tested (dynamic groups do not allow manual adds, which I did not try).
- The Notifications badge ("1") on the Okta dashboards was not looked at.

---

## Takeaways

- **Rules manage only what they add.** A manual membership survives a rule, so a role change can leave a user in two roles.
- **Rule values are matched exactly.** One capital letter stopped a rule from matching, and nothing flagged it.
- **Check group membership, not just the dashboard.** The dashboard showed the right tiles while the user was in the wrong groups.
- **Design for the role you haven't tested.** My role table assumed everyone was in `UG-Employees`, and one user's real membership broke that assumption.
- **A disabled account can still match a dynamic rule** unless the rule says otherwise, which ties back to the leaver script in Topic 7.
- **Validate Rules shows the reason** a user is excluded, condition by condition.
