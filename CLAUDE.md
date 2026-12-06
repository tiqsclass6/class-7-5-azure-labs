# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this repo is

A lab-course repository for **SEIR-1 — AWS Connectivity: Module 1** ("Balerica Bank"). It is documentation and verification tooling, not application code. It teaches a cross-cloud workforce identity design:

- **Microsoft Entra ID** — human identity authority (SAML for authentication, SCIM for provisioning users/groups).
- **AWS IAM Identity Center** (organization instance) — AWS workforce access broker, Permission Sets, account assignments.
- **AWS Managed Microsoft AD** (`corp.balericabank.com`, NetBIOS `BALBANK`) — Windows/Kerberos identity for the host `BALBANK-APP01`.
- **EC2 IAM role** (`BalericaLegacyBankEC2Role`) — workload identity for `BALBANK-APP01` calling AWS APIs.

These are three separate identity planes. Do not conflate them when editing docs or checker logic.

## Repository layout

```
balerica-bank/
├── gates/
│   ├── readme-lab-instructions.md   # Lab overview (SEIR-1), gate summaries (the only overview; gates/readme.md was removed)
│   └── gate01.md … gate12.md        # One lab gate each (objective, steps, verification)
├── python/
│   ├── Final_All_Gates_Checker.py   # Master verifier for Gates 01–12 (~2.6k lines)
│   ├── 1-5GatesChecker.py           # Earlier checker covering Gates 1–5 only
│   └── tests/test_checker_logic.py  # Offline unit tests for checker logic (make test)
├── scripts/                         # deploy.sh, cleanup.sh (cleanup and teardown), iam_role.sh (make deploy/cleanup/teardown/role)
├── evidence/gate01/ … gate12/       # Student evidence: screenshots, checker transcripts, gateNN-verification.json (complete for every gate doc's screenshot list; text records masked)
├── policies/                        # balerica_operator_policy.json, trust.json, Identity Center SAML .cer
├── reports/                         # Checker JSON reports (generated; hold account/tenant IDs, not for publishing)
├── Makefile                         # deploy, role, cleanup, teardown, check, check-foundations, check-revoked, test
├── balerica-network.env             # Network state from deploy.sh; after teardown only AWS_REGION and VPC_CIDR
├── .gitignore                       # Secrets, reports/, local state, caches
├── README.md                        # Project overview, results, evidence index
├── RUNBOOK.md                       # Build, test, revocation, evidence, teardown procedure
└── CLAUDE.md                        # This file
```

## Gate progression

Gates must be completed in order; each is validated before moving on.

| Gate | Topic                                                                                                                                                     |
|------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| 01   | Build AWS Managed Microsoft AD                                                                                                                            |
| 02   | Join BALBANK-APP01 to the domain (SSM, EC2 role)                                                                                                          |
| 03   | Enable IAM Identity Center as an **organization** instance                                                                                                |
| 04   | Create Entra gallery app "AWS IAM Identity Center" (SAML selected, federation not completed)                                                              |
| 05   | Complete SAML federation                                                                                                                                  |
| 06   | Enable SCIM provisioning (assigned users/groups only)                                                                                                     |
| 07   | Create `AWS_Balerica_ReadOnly`, `_Operators`, `_Admins` groups                                                                                            |
| 08   | Tag resources `Project=BalericaBank`, `Environment=SEIR`, `Application=BalericaLegacyBank`; create control `NOT-BALERICA-TEST01` (`Project=OtherProject`) |
| 09   | Create `BalericaBank-Operator` Permission Set (EC2 Describe/Start/Stop/Reboot, tag-conditioned)                                                           |
| 10   | Positive authorization test (expect allow on BALBANK-APP01)                                                                                               |
| 11   | Negative authorization test (expect deny on NOT-BALERICA-TEST01)                                                                                          |
| 12   | Remove user from Entra group, SCIM sync, verify revocation with a fresh session                                                                           |

## Key domain rules (keep consistent in all edits)

- **SAML = authentication. SCIM = provisioning/lifecycle. Permission Set = authorization. Resource tag = classification.** Do not use these interchangeably.
- Authorization-boundary tags (`Project`, `Environment`, `Application`) must not be modifiable by Operators; the Operator permission set must not grant `ec2:TerminateInstances`, `ec2:CreateTags`, `ec2:DeleteTags`, or AdministratorAccess.
- Gate 12 revocation tests must use a **fresh** browser session, fresh AWS session, and fresh CLI SSO session. Cached sessions are not valid revocation evidence.
- Evidence screenshots/output must never contain passwords, SCIM tokens, access keys, session tokens, cookies, or private keys.
- Troubleshooting follows layers: observe → collect evidence → identify layer → verify → repair. Don't "delete everything and start over." Don't troubleshoot AD when the problem is SAML, and vice versa.

## Checker (`python/Final_All_Gates_Checker.py`)

- **Standard library only.** Shells out to `aws` and `az` CLIs. Do not add third-party dependencies.
- **Read-only by design.** It must not create, update, tag, start, stop, reboot, or delete cloud resources. Gate 10/11 authorization checks use EC2 `--dry-run` (`DryRunOperation` = allowed, `UnauthorizedOperation` = denied). Gate 02 may use SSM `SendCommand` **only** for read-only PowerShell.
- **Never print or persist the SCIM access token.**
- Result vocabulary: `PASS`, `FAIL`, `ERROR`, `MANUAL`. `MANUAL` is deliberate for things that cannot be verified read-only; never convert it into a false `PASS`.
- Exit codes: `0` = no FAIL/ERROR; `2` = one or more FAIL/ERROR.
- Writes a JSON report (`balerica_all_gates_report.json`).
- All resource names and tags are CLI arguments with defaults matching the lab (see `parse_args()`, ~line 2476). Keep those defaults in sync with the gate docs when either changes.
- Common invocations are Make targets. `USER_UPN` is required. Reports go to `reports/`.
  ```bash
  make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
  make check-foundations USER_UPN=<test-user-upn>
  make check-revoked USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
  make test
  ```
  Infrastructure: `make deploy`, `make role`, `make cleanup` (billing only; keeps the network and EC2 role), `make teardown` (also removes the VPC, subnets, route tables, IGW, security groups, and EC2 role/profile, then clears the state file). Those require `EXPECTED_ACCOUNT_ID` and `EXPECTED_TENANT_ID` (`make role` does not).

## Editing conventions

- Gate docs follow a consistent structure: Objective → Architecture diagram (ASCII) → Steps → Verification → Expected results. Preserve that structure when editing.
- Architecture diagrams are plain-text ASCII in fenced `text` blocks. Keep them that way.
- When changing a default name, tag, or group in the checker, update the matching gate doc (and vice versa).
- Result counts in README section 4 ("N of N criteria") come from the gate doc's Success Criteria checklist and the matching `gateNN-verification.json`; Gate 09 is 24 of 24. Checker `PASS` counts (README section 5.1; Gate 09 has 21) measure something else, so do not mix the two. Verify a count against the checklist before writing it.
- `gates/readme-lab-instructions.md` is the only lab overview (`gates/readme.md` was removed). Keep it consistent with the gate docs and README section 4 when either changes.
- Do not add files under `evidence/` or `reports/` on the user's behalf; those are student output folders.

## Evidence

- **Naming.** `gateNN-screenshot-<N><letter>-<short-description>.<ext>`, where `N` is the "Screenshot N" number in the gate doc. Files from the original build have no prefix; captures from rebuilt labs use `gateNN-rebuild-…` (first rebuild) and `gateNN-rebuild2-…` (second rebuild, 2026-12-05 UTC). Checker transcripts are `.txt`. Do not rename existing files.
- **Workflow.** Capture to the scratchpad, mask, stage under `evidence-staging/gateNN/` in the scratchpad, then give the user a `cp` command. Never copy into `evidence/` yourself.
- **Masking.** Before staging, mask the AWS account ID (console badge, instance ARNs; `############` in text transcripts), the Entra tenant ID (certificate and metadata pages; `<tenant-id>` in text, including the Gate 04 line of checker transcripts, but `TENANT-ID-REDACTED` in XML, where angle brackets break the file; check that JSON and XML still parse), the account name and email, personal emails (for example the Entra provisioning notification email), and the browser bookmarks bar and profile picture. Lab identities (test UPNs, group names, the Identity Store ID) stay visible. Look at the image again after masking.
- **Masking state (2026-12-05).** Every text record in `evidence/` (JSON verification records, Gate 12 transcripts, the Gate 05 SAML `.xml`) has the account ID and tenant ID replaced with the placeholders above; a search found neither ID, and all JSON and the XML parse. Keep it that way: after adding or editing a text record, `grep -rlE` for both IDs and re-parse. README section 5.3 ("Text records") records this, so update it if the state changes. `reports/` is not masked (generated, not for publishing). The backup the masking command made (`../balerica-evidence-backup`, unmasked originals) was deleted on 2026-12-05 once the checks passed; a later masking run creates it again, and the user deletes it after the checks. Never copy from it into the repo. With it gone, `reports/` is the only place the real IDs remain.
- **Commands that edit evidence.** Changes to files already in `evidence/` are the user's to run; give the command with a backup step first. Write it for Git Bash and tell the user to run it in their Git Bash window: the `!` prefix in this session runs PowerShell, where `grep`, `sed -i`, and `while read` fail without changing anything. Use the bulk mask and check commands in RUNBOOK section 8.1 rather than writing new ones: they back up first, treat `.xml` separately, and end with an ID search plus JSON and XML parsing. RUNBOOK section 10.3 lists both known failures (ran in PowerShell; `<tenant-id>` broke the XML).
- **Browser captures** are read-only console views. Anything beyond reading, such as opening a Session Manager shell, needs the user's explicit approval for that action.
- **Gate 12 #11 and #12** (workload and domain health after revocation) need the lab running and the user revoked. `make check-revoked` passes `--skip-remote-windows`, so run the checker directly with `--expect-revoked` and without that flag. Log out the Operator CLI profile first; a cached session makes Gate 10 `FAIL`.
- **Gate 06 names differ from the doc.** The doc says `scimtest@TheoWAFUniversity…` and `AWS_SCIM_Gate06_Test`; the lab used `scimtest-gate06@theinternationalquietstorm.com` and `AWS_SCIM_Gate06`.
- **README sync.** When evidence files are added, update README section 3 (tree), 5.2 (embedded screenshots), and 5.3 (file table). Every `evidence/…` link must resolve. Masking rules live in three places, so change them together: this file (Evidence), RUNBOOK section 8.1, and README sections 3 (design rules) and 5.3 ("Text records").

## Known gaps

- The repo is not a git repository. Consider `git init` before large edits so changes are reviewable.

## Environment

- Developed on Windows 11 with Git Bash and PowerShell available. Use forward slashes or quoted paths in Bash commands.
- Running the checker requires the AWS CLI (with SSO profiles configured) and the Azure CLI, authenticated against the relevant tenant and account.
