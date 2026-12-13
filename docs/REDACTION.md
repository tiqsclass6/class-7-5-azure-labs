# **Screenshot Redaction**

Use this list before any PNG goes into git, a public README, or class chat that might be forwarded.

Export **flattened PNG/JPEG**. Do not leave movable black rectangles in an editor file.

---

## **Always Cover**

| **Field**                                                       | **Why**                                                                                               |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| **Subscription ID (GUID)**                                      | Identifies the Azure environment. Also appears inside `ResourceId` and sometimes in the command line. |
| **Tenant ID / `TenantId` / `HomeTenantId`**                     | Identifies the Entra tenant. Repeats inside `ExtendedProperties` and `HomeAccountId`.                 |
| **Account / UPN**                                               | Identifies the operator and the `onmicrosoft.com` domain.                                             |
| **Tenant display name**                                         | Organization identity.                                                                                |
| **Chewbacca UPN**                                               | Contains the tenant domain.                                                                           |
| **Chewbacca object ID**                                         | Tenant-specific user GUID.                                                                            |
| **`GCP_Admins` object ID / `PrincipalId`**                      | Tenant-specific group GUID.                                                                           |
| **Role-assignment `Id`**                                        | Tenant-specific assignment identifier (may be an opaque string, not a GUID).                          |
| **`HomeAccountId`**                                             | Concatenates a user identifier and the tenant ID.                                                     |
| **Passwords, auth codes, tokens, client secrets, private keys** | Credentials. Never screenshot these.                                                                  |
| **Profile photo**                                               | Shows the operator. It appears in the top-right corner of the Azure and Entra portals.                |
| **Full name and personal email addresses**                      | Identify the operator. Check account badges, notification settings, and document owner fields.        |
| **Windows username and PC name**                                | Appear in terminal prompts and in file paths such as `C:\Users\...`.                                  |

The Python connectivity script (`python/azure_connectivity_test.py`) prints **subscription ID** and **tenant ID** in the subscription list and the final report. Cover those the same way as Az output.

If the subscription **display name** is organization-specific, cover that too. A generic `Azure subscription 1` can stay visible.

Resource group names are not credentials. Still cover them for a public portfolio.

---

## **Leave Visible**

These prove the lab without identifying the tenant:

- PowerShell version (`7.6.5`)
- Python version (`3.14.7`)
- `AzureCloud` / `Global`
- `westus`
- `Succeeded`
- `=== TEST COMPLETE ===` / six Python gates `PASS`
- `Pay-As-You-Go` / `RoleBased` policy labels
- `Chewbacca` display name
- `GCP_Admins`
- `IsAssignableToRole = True`
- `DirectoryScopeId = /`
- `Global Administrator`
- Built-in Global Administrator role-definition ID `62e90394-69f5-4237-9190-012177145e10` (this is a Microsoft well-known ID, not a tenant secret)
- Microsoft Graph public client ID `14d82eec-204b-4c2f-b7e8-296a70dab67e` (Graph PowerShell)
- Commands that only reference variables (`$Chewbacca.Id`, `$GCPAdmins.Id`)

---

## **Less Obvious Places**

- **The browser address bar.** A Microsoft sign-in page can show the tenant ID in its URL.
- **IDs inside other IDs.** A provisioning job ID can contain the tenant ID without dashes, so a search for the normal format misses it.
- **Partly covered text.** If the tops of the letters show, the text can still be read. Use a solid box, not a light blur, then look at the saved file again.
- **Copies of the same image.** If a screenshot is saved under two names, cover both.
- **Text files and Git history.** Search transcripts, JSON files, and commit details too. Deleting a value in a new commit does not remove it from earlier ones, so redact before the first push.

---

## **Command-Line Trap**

If you type a GUID into `Set-AzContext -Subscription "..."`, redact **the command**, not just the output.

Prefer:

```powershell
Set-AzContext -Subscription $SubscriptionId
```

after reading the ID from a local, gitignored value.

---

## **Password Trap**

```powershell
# WRONG — the quoted string is the prompt, and it will appear in history
$InitialPassword = Read-Host "ActualPasswordShouldNeverGoHere" -MaskInput

# RIGHT — prompt is descriptive; you type the secret afterward
$InitialPassword = Read-Host "Enter a temporary password for Chewbacca" -MaskInput
```

`-MaskInput` only hides what you type after the prompt. Rotate the password if it ever landed in a prompt, chat, or screenshot.
