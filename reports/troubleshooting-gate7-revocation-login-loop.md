# **Troubleshooting Report — Gate 7 Denial Appears as a Repeating Sign-In Prompt**

**Lab:** SEIR-1 Cross-Cloud IAM — Gate 7 (step 7.15)
**Date:** 2026-11-10
**User:** `tiqs-devsecops@tiqs.net` (object ID `0f52a134-d673-43ca-b0b5-82bde364f0c9`)
**Group:** `SEIR_ARC_Users` (`4effd135-e7d9-48da-9eb8-5024365ef87b`)
**Target:** `seir-crosscloud-01`

---

## **Symptom**

After removing the group's `Virtual Machine User Login` role assignment, a
fresh Remote Desktop connection to `seir-crosscloud-01` with web-account
sign-in showed the Microsoft **Enter password** page for
`tiqs-devsecops@tiqs.net`.

After the password was entered, the same prompt appeared again, repeatedly. No
Windows session was created and no explicit error message was displayed.

The lab instructions describe the expected denial as a message such as
"Your account is configured to prevent you from using this device," so the loop
needed to be confirmed as an authorization denial rather than a password,
network, or service problem.

---

## **Suspected Layer**

```text
AZURE RBAC  ->  authorization (expected, by design of Gate 7)
```

Every other layer was checked and found healthy (see Relevant Output).

---

## **Commands Used**

Role revocation (Gate 7.9), using the recorded assignment ID:

```bash
az role assignment delete --ids "$ROLE_ASSIGNMENT_ID"
```

Authorization checks (workstation):

```bash
az role assignment list --assignee-object-id "$GROUP_OBJECT_ID" --scope "$ARC_RESOURCE_ID" -o table
az role assignment list --assignee-object-id "$USER_OBJECT_ID" --scope "$ARC_RESOURCE_ID" \
    --include-inherited --include-groups -o table
```

Identity and infrastructure checks:

```bash
az rest --method get --url "https://graph.microsoft.com/v1.0/users/$USER_OBJECT_ID?\$select=userPrincipalName,accountEnabled,userType" -o table
az ad group member check --group "$GROUP_OBJECT_ID" --member-id "$USER_OBJECT_ID"
gcloud compute instances describe seir-crosscloud-01 --zone=us-central1-a --format="table(name,status)"
az connectedmachine show --name seir-crosscloud-01 --resource-group SEIR-ARC-RG --query "{Name:name,Status:status}" -o table
az connectedmachine extension show --resource-group SEIR-ARC-RG --machine-name seir-crosscloud-01 \
    --name AADLoginForWindows --query properties.provisioningState -o tsv
python verify_final_all_gates.py --user-upn tiqs-devsecops@tiqs.net
```

---

## **Relevant Output**

Revoked assignment (recorded before deletion):

```text
Role                        AssignmentId
--------------------------  ------------------------------------
Virtual Machine User Login  74b6b2b0-c8e3-4d8d-9163-e1ae7634a298
```

State after revocation:

| **Layer**                 | **Check**                               | **Result**                      |
|---------------------------|-----------------------------------------|---------------------------------|
| **GCP compute**           | `gcloud compute instances describe`     | `RUNNING`                       |
| **Network**               | Verifier TCP/3389 test                  | `<VM_PUBLIC_IP>:3389 reachable` |
| **Azure Arc**             | `az connectedmachine show`              | `Connected`                     |
| **Entra login extension** | `properties.provisioningState`          | `Succeeded`                     |
| **Entra device**          | Verifier                                | `seir-crosscloud-01` present    |
| **Entra user**            | Graph `$select=accountEnabled,userType` | `True`, `Member`                |
| **Group membership**      | `az ad group member check`              | `true`                          |
| **Group role**            | `az role assignment list` (group)       | empty                           |
| **Effective user role**   | `--include-inherited --include-groups`  | empty                           |

Final verifier:

```text
[PASS] No direct/inherited user VM login role
[PASS] Group has no VM login role
[PASS] NO effective VM login authorization
       Direct + inherited + group-derived login roles are absent.
[PASS] RDP network path still works
       <VM_PUBLIC_IP>:3389 reachable. Any new login denial should be IAM, not network failure.

PASS: 49   FAIL: 0   ERROR: 0   MANUAL: 5
AUTOMATED FINAL-STATE VERIFICATION PASSED
```

---

## **Diagnosis**

The only layer that changed between the last successful login (Gate 6.17) and
this attempt is Azure RBAC: the group's `Virtual Machine User Login`
assignment was removed. Network, compute, Arc, device identity, the user
account, and group membership were all confirmed unchanged and healthy.

The behavior is consistent with an **authorization** denial at the Windows
logon:

```text
1. Entra authenticates tiqs-devsecops@tiqs.net        (password accepted)
2. Entra issues the RDP and VM sign-in tokens         (logged as Success)
3. Windows on the VM evaluates login authorization
4. No Virtual Machine User Login role exists          (logon refused)
5. The client starts authentication again             (prompt repeats)
```

With web-account RDP sign-in, the client does not always present a
descriptive error; it may simply re-prompt.

### **Sign-in log evidence (retrieved 2026-11-16)**

The Azure activity log dates the revocation; the Entra sign-in logs (interactive
and non-interactive) show what Entra did afterwards. Times in UTC (PST = UTC−8).

| **UTC**      | **Source**          | **Event**                                                  | **Result** |
|--------------|---------------------|------------------------------------------------------------|------------|
| **04:22:59** | Azure activity log  | `roleAssignments/delete` (group role, Gate 7.9)            | Succeeded  |
| **04:26:31** | VM `<VM_PUBLIC_IP>` | Microsoft Authentication Broker → Windows Azure AD         | 0          |
| **04:26:32** | VM `<VM_PUBLIC_IP>` | Windows Sign In → Azure Windows VM Sign-In                 | 0          |
| **04:26:52** | Workstation         | Microsoft Remote Desktop Client → Microsoft Remote Desktop | 0          |
| **04:26:54** | VM `<VM_PUBLIC_IP>` | Windows Sign In → Azure Windows VM Sign-In                 | 0          |
| **04:44:06** | VM `<VM_PUBLIC_IP>` | Microsoft Authentication Broker → Windows Azure AD         | 0          |
| **04:44:07** | VM `<VM_PUBLIC_IP>` | Windows Sign In → Azure Windows VM Sign-In                 | 0          |
| **04:44:34** | Workstation         | Microsoft Remote Desktop Client → Microsoft Remote Desktop | 0          |
| **04:44:37** | VM `<VM_PUBLIC_IP>` | Windows Sign In → Azure Windows VM Sign-In                 | 0          |

**Every Entra entry after the revocation is a success (error code `0`).** The
sign-in log records **authentication and token issuance**, and those kept
working — exactly as Gate 7 intends. The denial is therefore **not** visible in
Entra. It happened at the Windows logon on the VM, so the authoritative record
of it is the VM's own Security event log (see Verification).

This corrects an earlier expectation in this report that a Failure entry would
appear in the Entra sign-in log.

---

## **Remediation**

None required. This is the intended final state of the lab.

Deliberately **not** done:

- Password reset (authentication was working)
- Re-adding the role (would undo Gate 7)
- Removing the user from the group, disabling the user, removing
  `AADLoginForWindows`, or disconnecting Arc (all must remain intact)

---

## **Verification**

- Final verifier: **49 PASS / 0 FAIL / 0 ERROR**, including all three
  Gate 7 authorization checks and the network-path check.
- Repeated fresh sign-in attempts did not produce a Windows session.
- Entra sign-in logs: authentication still succeeded after the revocation (see
  Diagnosis) — Entra was healthy, as required.
- **VM Security log (2026-11-16):** the VM was started and accessed as
  `seir-local-admin` (a local account, which does not depend on RBAC), and the
  Security log was queried for logons by the Entra user from 04:20 to 05:00 UTC
  on 2026-11-10:

  ```powershell
  Get-WinEvent -FilterHashtable @{LogName='Security';Id=4624,4625;StartTime=[datetime]'2026-11-10T04:20:00Z';EndTime=[datetime]'2026-11-10T05:00:00Z'} | Where-Object { $_.Message -match 'tiqs-devsecops' } | Select-Object TimeCreated, Id
  ```

  ```text
  TimeCreated            Id
  -----------            --
  11/10/2026 4:21:48 AM  4624
  11/10/2026 4:21:45 AM  4624
  11/10/2026 4:21:44 AM  4624
  ```

  | **UTC**      | **Event**                                    | **Meaning**                                      |
  |--------------|----------------------------------------------|--------------------------------------------------|
  | **04:21:44** | 4624 successful logon, `tiqs-devsecops`      | Last login **before** revocation                 |
  | **04:22:59** | Group role assignment deleted (activity log) | Revocation                                       |
  | **04:26**    | Entra issued tokens (sign-in log, error `0`) | Authentication still works                       |
  | **04:44**    | Entra issued tokens (sign-in log, error `0`) | Authentication still works                       |
  | **—**        | **No 4624 for `tiqs-devsecops` after 04:23** | **No Windows session was ever created — denied** |

  The three 4624 events match the Entra *Windows Sign In* entries at
  04:21:43–04:21:48 to the second, which confirms the VM clock is in UTC.

  This is the core evidence for Gate 7: Entra kept authenticating the user, but
  Windows never let that user log on after the role was removed.

  No **4625** (failed logon) event names the user either. The refusal was not
  recorded as a failed logon under the user's name.

---

## **Residual Notes**

- Role removal does not end sessions that are already open, and enforcement can
  lag by several minutes. Each test therefore used a full sign-out followed by
  a new connection.
- To restore access later (after grading), re-assign the role to the
  **group**, not the user.

---

## **Lesson**

```text
A correctly revoked environment is not a broken environment.
Authentication succeeded. Authorization did not. Everything else stayed healthy.
```
