# **Troubleshooting Report — `azcmagent check` Fails Before Onboarding**

**Lab:** SEIR-1 Cross-Cloud IAM — Gate 2 (step 2.17)
**Date:** 2026-11-09
**VM:** `seir-crosscloud-01` (Windows Server 2025, GCP `us-central1-a`)
**Agent:** Azure Connected Machine agent `1.70.03595.3521`

---

## **Symptom**

Running the connectivity check exactly as written in `gate2.md`, inside the VM
(PowerShell as Administrator):

```powershell
azcmagent check
```

```text
INFO    Please provide the required arguments(s) for the command. Refer to the help page (azcmagent commandName --help) for the required arguments and valid inputs.
INFO    For more troubleshooting tips, please refer to https://aka.ms/arc/azcmerror
INFO    AZCM0023: Supplied arguments do not satisfy the requirements
FATAL   The --location flag must be set if the machine is not connected to Azure.
```

No connectivity results were produced.

---

## **Suspected Layer**

```text
TOOL USAGE  ->  azcmagent command arguments (lab instructions)
```

Not network: the earlier step 2.12 had already shown outbound HTTPS working
(`Test-NetConnection management.azure.com -Port 443` → `True`). The message is
an argument-validation error (`AZCM0023`), raised before any network test ran.

---

## **Commands Used**

```powershell
azcmagent check
azcmagent check --location eastus
```

---

## **Relevant Output**

```text
AZCM0023: Supplied arguments do not satisfy the requirements
FATAL   The --location flag must be set if the machine is not connected to Azure.
```

---

## **Diagnosis**

Several Azure Arc endpoints are **regional** (for example, the guest
configuration service for the chosen region). Before `azcmagent connect` runs,
the agent has no stored configuration, so it does not know which region to
test. After the machine is connected, the region is read from the agent's
configuration and the flag is no longer required.

`gate2.md` step 2.17 places `azcmagent check` **before** step 2.18
(`azcmagent connect`), but omits `--location`.

---

## **Remediation**

Pass the same region that will be used for onboarding:

```powershell
azcmagent check --location eastus
```

No configuration was changed.

---

## **Verification**

- `azcmagent connect` (step 2.18) succeeded, which requires the same endpoints
  the check tests.
- `azcmagent show` reported:

  ```text
  Agent Status                            : Connected
  Location                                : eastus
  Dependent Service Status
    Agent Service (himds)                 : running
    Azure Arc Proxy (arcproxy)            : running
    Extension Service (extensionservice)  : running
    GC Service (gcarcservice)             : running
  ```

- The final verifier reported `[PASS] Azure Arc status  Connected`.

- `azcmagent check` (no flag, run inside the VM on 2026-11-16 after a restart;
  the agent now reads the region from its own configuration):

  ```text
  INFO    Cloud: AzureCloud
  INFO    Testing connectivity to endpoints that are needed to connect to Azure...
  Use Case |Endpoint                                              |Reachable |Private |TLS     |Proxy
  core     |https://agentserviceapi.guestconfiguration.azure.com |true      |false   |TLS 1.3 |not used
  core     |https://eastus-gas.guestconfiguration.azure.com      |true      |false   |TLS 1.3 |not used
  core     |https://gbl.his.arc.azure.com                        |true      |false   |TLS 1.3 |not used
  core     |https://gbl.his.arc.azure.com/eus/his                |true      |false   |TLS 1.3 |not used
  core     |https://login.microsoftonline.com                    |true      |false   |TLS 1.3 |not used
  core     |https://management.azure.com                         |true      |false   |TLS 1.3 |not used
  core     |https://pas.windows.net                              |true      |false   |TLS 1.3 |not used
  ```

  All seven required endpoints are reachable over TLS 1.3 with no proxy. The
  region-specific endpoints (`eastus-gas`, `/eus/his`) confirm the agent is
  using `eastus` — the value that `--location` had to supply before onboarding.

---

## **Residual Notes**

- **To report to instructor:** add `--location eastus` to the `azcmagent check`
  command in `gate2.md` step 2.17.

---

## **Lesson**

```text
An argument error is not a connectivity error.
Read the error class (AZCM0023) before investigating the network.
```
