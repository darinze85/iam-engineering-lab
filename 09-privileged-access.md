# 09 - Privileged access

**Identity providers:** Okta (Integrator Free Plan org). The Entra side is the PIM topic in my Entra lab and is not rebuilt here: [Entra identity lab, 03 Privileged Identity Management](https://github.com/darinze85/entra-identity-lab/blob/main/03-privileged-identity-management.md).

Built a delegated Okta admin with a **custom admin role** and a **resource set**, so one test user can work only on one group, the users in that group, and one app. Then tested what she could and could not do, changed the role and the resource set after the first test failed to show any users, and read the audit events in the System Log.

Org URL, tenant name, admin names and IP addresses are blacked out in the screenshots or left out. Placeholder: `<okta-org>`. All users are made up. No scripts were used in this topic. Okta Privileged Access (a separate paid product) is not part of this lab.

---

## Concepts

- **Standard role:** a built-in admin role with fixed permissions. In Topic 1 the Help Desk Administrator could be limited to a group.
- **Custom role:** a role built from individual permissions. It says **what** the admin can do.
- **Resource set:** a named list of resources (groups, apps, users and more). It says **where** the permissions apply. Resource sets are only used with custom roles.
- **Assignment (binding):** admin + custom role + resource set. All three are needed.
- **Least privilege:** the admin gets only the permissions the job needs, on only the resources it covers.

### Okta vs Entra

| Concept | Okta | Entra |
|---|---|---|
| What an admin can do | Custom role permissions | Role (built-in or custom) |
| Where it applies | Resource set (groups, apps, users) | Administrative units or role scope |
| Standing or temporary | Standing assignment (what I built) | PIM: eligible, then activate with MFA and a justification, optionally with approval, for a limited time |
| Where changes are logged | System Log | Audit log (PIM: Resource audit) |

The Entra side was built in the Entra lab and is linked at the top, not repeated.

### Topic 1 vs this topic

| | Topic 1: standard Help Desk Administrator | Topic 9: custom role + resource set |
|---|---|---|
| Permissions | Fixed by Okta (including password reset) | Chosen one by one by me |
| Scope | One group, picked when assigning | A resource set holding a group, an app and the users of that group |
| Users she can see | The group's members were visible without any extra step | Only herself until a Users resource was added to the set |

---

## Configuration

Nine steps. 📸 marks a screenshot that is in this repo.

### 1. Check that custom roles exist in the org

**Security > Administrators > Roles** shows a **Create new role** button. Custom roles are available on this Integrator org.

### 2. Create the custom role

Role `Finance-Group-App-Admin`. First version, 5 permissions: view users and their details, edit users' group membership, view groups and their details, manage group membership, view application and their details.

I had planned a fifth permission for managing users' application assignments. It is not in the role (see Skipped and unresolved).

📸 ![Role, first version](images/152-okta-custom-role-first-version-preview.png)

### 3. Create the resource set

**Security > Administrators > Resources > Create new resource set:** `RS-Finance`, with the group `UG-Finance` and the app `App-Finance-Portal` (the bookmark app from Topic 8).

📸 ![Resource set, group and app](images/153-okta-resource-set-group-and-app.png)

### 4. Remove the old role

Removed Priya's Help Desk Administrator assignment from Topic 1, so only the custom role applies to her.

### 5. Assign the custom role

Assigned `Finance-Group-App-Admin` with `RS-Finance` to Priya. The assignment page shows a yellow warning that I could not explain (see Skipped and unresolved).

📸 ![Assignment page and warning](images/159-okta-assignment-warning.png)

### 6. First test as Priya

Signed in as Priya in a private window. Results are in the Verification section. The key result: she could open the group and the app but saw no users, only herself.

### 7. Add the users to the resource set, and change the role

Two changes after the first test:

- **Role:** added the **Manage users** permission. The final role has 4 permissions: Manage users, view groups and their details, manage group membership, view application and their details. It replaced the two narrower user permissions. I did not capture when this change was made or its System Log event.
- **Resource set:** edited `RS-Finance` and added a Users resource. The Users type offers **All users** and **Select users**; Select users accepts a group. I chose all users within `UG-Finance`.

Okta warned that the resource set was already assigned to Priya and that changes are processed in the background. I waited about two minutes.

📸 ![Users options](images/154-okta-resource-set-users-options.png)

📸 ![Resource set with users](images/155-okta-resource-set-with-users.png)

📸 ![Role, final version](images/157-okta-custom-role-final-preview.png)

### 8. Retest as Priya

Fresh private window. Results are in the Verification section.

📸 ![Priya's view of UG-Finance](images/156-okta-priya-sees-finance-members.png)

### 9. Read the System Log

**Reports > System Log**, searched for resource set events. Three events came back.

📸 ![System Log](images/158-okta-system-log-resource-set-events.png)

---

## Verification

### First test (role before the changes in step 7)

| Test | Result (as reported) |
|---|---|
| Open `UG-Finance` | Allowed, but no members were listed |
| Open `App-Finance-Portal` | Allowed |
| Add Sam to `UG-Finance` | Denied |
| Open `UG-IT` | Denied |
| Open `App-IT-Tools` | Denied |
| Create a new group | Denied |
| Users list | Only Priya herself |

Deactivating a user could not be tested because no other user was visible.

### Retest (after the role and resource set changes)

| Test | Result |
|---|---|
| Priya's users list | Only the members of `UG-Finance` (Omar and Maya). Screenshot in step 8. |
| Other users (Ava, Sam, Break Glass) | Not in her list |
| Add Sam to `UG-Finance` as super admin | Sam appeared in Priya's list (reported). Her scope follows group membership. |
| Remove Sam from the group, then **Assign people** and search for Sam | Priya could not find him (reported) |
| Open Omar's profile | A **Deactivate** option was offered. I did not run it, and Omar stayed Active. |

### Audit trail (System Log)

| Time | Event | Targets |
|---|---|---|
| 11:36:04 | Resource set created | `RS-Finance`, `UG-Finance` (UserGroup), one more target |
| 11:38:06 | Member bindings added to Resource set | `RS-Finance`, role `Finance-Group-App-Admin`, one more target (Priya, per my check of the expanded row; not shown in the screenshot) |
| 11:52:53 | Resources added to Resource set | `RS-Finance`, "All users within group UG-Finance" (Resource), one more target |

Okta logs resource sets and bindings as their own events, different from Topic 1's standard role events (`ROLE_ASSIGNED` and `ROLE_TARGET_ASSIGNED`). The search returned only these three events. The role's creation and the Manage users change are not in the result, so I have no log evidence for them.

---

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| Priya could open the group and app but saw no users and could not add Sam | The resource set held a group and an app, with no Users resource. Likely cause, not isolated: the role and the resource set both changed before the retest, so I cannot say which change made users visible. | Added all users within `UG-Finance` to the resource set and added Manage users to the role. |
| Assumed the Users resource only offered All users or a hand-picked list | I only looked at the first screen of the dialog. **Select users** accepts a group. | Chose users from `UG-Finance`. The scope then followed group membership. |
| Role did not match what I planned: no permission for application assignments | I did not select it and do not remember whether the form offered it. | Left as is. For `App-Finance-Portal` the admin can view the app only. |
| **Deactivate** was offered on a user although the first role had no such permission | The role was changed to Manage users. I did not confirm exactly which actions that permission covers. | Did not run it. Recorded as offered, not executed. |
| Editing the resource set showed an "Admin assignment change" notice | The set was already assigned to Priya, and changes are processed in the background | Continued and waited about two minutes before retesting |

---

## Skipped, not tested, or unresolved

- The yellow warning on the assignment page ("Resource set includes resources that are not affected by the permissions in the role") was not explained. Both the group and the app are covered by role permissions as far as I can tell. I did not find which resource it meant.
- Deactivate was offered but not executed, so I did not prove that Priya can deactivate users. A disposable test user was considered and skipped.
- I did not click the remove icons on group members. If a member leaves `UG-Finance` they leave Priya's scope, and she could not add them back.
- When the role was changed to Manage users is not captured, and the log search did not return the role's creation or change events.
- The third target of the binding event is recorded as Priya from my check of the expanded row, not from the screenshot.
- The application-assignment permission: I do not remember whether it was offered.
- One admin and one resource set only. I did not test the custom role assigned to a group of admins, or two admins with different resource sets.
- Entra: not built here. See the link at the top.

---

## Takeaways

- **A custom role and a resource set are two halves.** The role says what, the set says where. Without the right resources in the set the role does nothing, which is what the first test showed.
- **A group in a resource set does not include its people.** Users needed their own resource. With a standard role in Topic 1, the group's members were visible without it.
- **Delegated reach follows group membership.** Adding Sam to `UG-Finance` put him in Priya's scope straight away, so group changes are also admin-scope changes.
- **Check the final permission list, not the plan.** The role ended up with Manage users, a broader permission than the two I started with, and Deactivate appeared.
- **Names can overstate.** `Finance-Group-App-Admin` can only view the app.
- **Temporary vs standing:** Okta's assignment here is standing. Entra PIM makes the same kind of role eligible and requires activation, covered in the Entra lab.
