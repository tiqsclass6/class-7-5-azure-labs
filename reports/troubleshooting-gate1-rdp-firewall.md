# **Troubleshooting Report — RDP Exposed to the Internet by a Default Firewall Rule**

**Lab:** SEIR-1 Cross-Cloud IAM — Gate 1
**Date:** 2026-11-09
**VM:** `seir-crosscloud-01` (`us-central1-a`, external IP `<VM_PUBLIC_IP>`)
**GCP project / network:** `class-6-5-tiqs` / `default` (auto-mode VPC)

---

## **Symptom**

Nothing visibly failed. RDP to the VM worked, and the restricted rule `seir-allow-rdp` had been created correctly for my workstation's `/32`.

However, Gate 1 requires:

```text
RDP is restricted to the student's source IP.
```

Because RDP *worked*, the open question was **which rule was allowing it**.
A successful connection proves that *some* rule permits TCP/3389 — it does not prove that *only* the intended rule does.

---

## **Suspected Layer**

```text
GCP NETWORK  ->  VPC firewall rules
```

Not Windows, not Azure. Azure was not yet part of the architecture.

Reasoning: an auto-mode `default` VPC is commonly created with a pre-populated set of `default-allow-*` rules, including one for RDP. GCP firewall rules are **additive (allow-only)** — if any enabled rule allows a connection, it is allowed. A narrow `/32` rule cannot restrict access if a broader rule also applies.

---

## **Commands Used**

List every firewall rule on the VM's network (workstation, MSYS2 bash):

```bash
gcloud compute firewall-rules list --filter="network:default" \
    --format="table(name,sourceRanges.list(),allowed[].map().firewall_rule().list(),targetTags.list(),disabled)"
```

Confirm the workstation's current public IP before changing anything, so the fix would not lock me out:

```bash
curl -sS --ssl-no-revoke https://api.ipify.org; echo
```

---

## **Relevant Output**

```text
NAME: default-allow-rdp
SOURCE_RANGES: 0.0.0.0/0
ALLOW: tcp:3389
TARGET_TAGS:
DISABLED: False

NAME: seir-allow-rdp
SOURCE_RANGES: <HOME_IP>/32
ALLOW: tcp:3389
TARGET_TAGS: seir-rdp
DISABLED: False
```

(The full list also contained `default-allow-http`, `default-allow-icmp`, `default-allow-internal`, and `default-allow-ssh`.)

Workstation public IP:

```text
<HOME_IP>
```

---

## **Diagnosis**

`default-allow-rdp` allowed TCP/3389 from `0.0.0.0/0` and had **no target tags**. A rule with no target tags applies to **every instance on the network**, including `seir-crosscloud-01`.

Therefore:

```text
Internet (0.0.0.0/0)  --TCP 3389-->  default-allow-rdp  -->  seir-crosscloud-01   (ALLOWED)
My workstation (/32)  --TCP 3389-->  seir-allow-rdp     -->  seir-crosscloud-01   (ALLOWED)
```

The VM's RDP port was reachable from the entire Internet, with a local administrator account (`seir-local-admin`) present. The intended `/32` restriction had no effect.

The public IP matched the `seir-allow-rdp` source range, so removing the broad rule would not interrupt my own access.

### **Why the lab verifier did not catch this**

`1-4-verify_all_gates.py` inspects only the source ranges of the rule named `seir-allow-rdp`. It reported:

```text
[PASS]  RDP is not world-open
        <HOME_IP>/32
```

It does not evaluate *other* rules that also open TCP/3389 to the instance, so a world-open `default-allow-rdp` passes unnoticed.

---

## **Remediation**

Smallest, reversible change: **disable** (not delete) the world-open rule.

```bash
gcloud compute firewall-rules update default-allow-rdp --disabled
```

```text
Updated [https://www.googleapis.com/compute/v1/projects/class-6-5-tiqs/global/firewalls/default-allow-rdp].
```

Why disable instead of delete:

- Fully reversible: `gcloud compute firewall-rules update default-allow-rdp --no-disabled`
- Preserves the original rule as evidence.
- Only one VM existed in the project, so no other workload depended on it.

No other rules, the VM, or Windows were changed.

---

## **Verification**

Firewall state after the change:

```bash
gcloud compute firewall-rules list --filter="name~rdp" \
    --format="table(name,sourceRanges.list(),targetTags.list(),disabled)"
```

```text
NAME: default-allow-rdp
SOURCE_RANGES: 0.0.0.0/0
TARGET_TAGS:
DISABLED: True

NAME: seir-allow-rdp
SOURCE_RANGES: <HOME_IP>/32
TARGET_TAGS: seir-rdp
DISABLED: False
```

RDP still reachable from my workstation — now only through `seir-allow-rdp`
(Windows PowerShell):

```powershell
Test-NetConnection <VM_PUBLIC_IP> -Port 3389
```

```text
RemoteAddress RemotePort TcpTestSucceeded
------------- ---------- ----------------
<VM_PUBLIC_IP>       3389             True
```

Final verifier (after Gate 7) confirms the network layer remained correct:

```text
[PASS] RDP firewall rule exists                  seir-allow-rdp
[PASS] Firewall permits TCP/3389
[PASS] RDP is not open to the Internet           <HOME_IP>/32
[PASS] Firewall targets RDP VM tag               seir-rdp
[PASS] TCP/3389 reachable from this desktop
```

---

## **Side Issues Encountered During Diagnosis**

| **Issue**                                                                     | **Cause**                                                                                   | **Resolution**                                                                                  |
|-------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------|
| **`Invalid list filter expression` when filtering on `allowed[].ports:3389`** | gcloud cannot translate that filter into a server-side query                                | Filtered on `network:default` (and later `name~rdp`) instead                                    |
| **`curl: (35) schannel ... CRYPT_E_NO_REVOCATION_CHECK`**                     | Windows Schannel could not reach the certificate revocation server and treats that as fatal | `--ssl-no-revoke` (certificate is still validated; only the online revocation check is skipped) |

---

## **Residual Risk / Follow-Up**

- **Exposure window:** RDP was open to `0.0.0.0/0` from VM creation (2026-11-09 16:49 PST) until `default-allow-rdp` was disabled later that evening. Internet-facing RDP is typically scanned within minutes.
- `seir-local-admin` used the strong password generated by `gcloud compute reset-windows-password`, which limits brute-force risk.
- **Recommended check (not yet performed):** review the VM's Security event log for failed logons (Event ID 4625) from unknown sources during the exposure window:

  ```powershell
  Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4625} -MaxEvents 50 |
      Select-Object TimeCreated, @{n='Source';e={$_.Properties[19].Value}}
  ```

- `default-allow-ssh` (`0.0.0.0/0`, TCP/22, all instances) remains enabled. It does not affect this Windows VM, but would expose any Linux VM later created on this network.
- **To report to instructor:** the verifier should check *all* enabled rules that allow TCP/3389 to the instance, not only `seir-allow-rdp`.

---

## **Lesson**

```text
A firewall ALLOW rule cannot restrict access.
Only the absence of broader ALLOW rules can.
```

A working connection proves a path exists — not that it is the *only* path. Inspect every rule that applies to the target before concluding access is restricted.
