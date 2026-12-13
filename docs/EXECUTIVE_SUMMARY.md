# **Executive Summary: Balerica Bank Cross-Cloud Workforce Identity**

**Lab:** SEIR-1 AWS Connectivity, Module 1
**Author:** T.I.Q.S.
**Results as of:** December 12, 2026

---

## **Bottom line**

Balerica Bank can grant and remove a person's AWS access entirely from Microsoft Entra ID. One group change in Entra gives an operator access to the bank's server, and one group change takes it away. Neither change touches the server, its AWS role, or the AWS access policy.

All 12 lab gates are complete. The latest automated check, run against a newly rebuilt lab on December 12, returned **105 passes, 0 failures, and 0 errors**. The other 10 checks need a person to confirm them, and the evidence for those is on file from the earlier builds.

---

## **The problem**

Balerica Bank runs a legacy Windows application on one AWS server, `BALBANK-APP01`. Its operators need to start, stop, and reboot that server and nothing else. Managing their access separately in AWS would mean a second set of accounts to maintain, and a departing employee could keep access that nobody remembered to remove.

---

## **What was proven**

| **Question**                                           | **Result** | **How it was tested**                                                                                        |
|--------------------------------------------------------|------------|--------------------------------------------------------------------------------------------------------------|
| **Can an operator manage the bank's server?**          | Yes        | The operator signed in through Entra, then stopped, started, and rebooted `BALBANK-APP01` (Gate 10)          |
| **Can the same operator touch another team's server?** | No         | AWS denied start, stop, reboot, terminate, and tag changes on a control server in the same account (Gate 11) |
| **Does removal in Entra end AWS access?**              | Yes        | After removal from the Entra group, new browser and command-line sessions could not get AWS access (Gate 12) |
| **Does removing a person disturb the application?**    | No         | With the user removed, the server stayed healthy and joined to its Windows domain                            |
| **Can the environment be rebuilt reliably?**           | Yes        | Three scripted rebuilds each returned the same result: 105 passes, 0 failures, 0 errors                      |

---

## **How it works**

Three kinds of identity are kept separate, so a change to one does not affect the others.

| **Identity** | **Managed by**                                      | **What it controls**                                 |
|--------------|-----------------------------------------------------|------------------------------------------------------|
| **People**   | Microsoft Entra ID, through AWS IAM Identity Center | Who can sign in, and what they may do in AWS         |
| **Windows**  | AWS Managed Microsoft AD                            | The server's membership in the bank's Windows domain |
| **Server**   | An AWS role attached to the server                  | What the server itself may do in AWS                 |

Entra confirms who the person is and keeps the AWS user and group list in step with its own. An AWS policy then allows start, stop, and reboot only on servers tagged as Balerica Bank resources. Operators cannot delete servers or change the tags that define the boundary.

---

## **Risks to manage**

| **Risk**                           | **What the lab showed**                                                                                                                | **Recommendation**                                                        |
|------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------|
| **Removal is not instant**         | A session opened before the removal kept working. Sessions last up to one hour.                                                        | For an urgent removal, end active sessions as well as changing the group  |
| **Removal can look incomplete**    | On one rebuild, AWS disabled the user but still listed them in the operators group until a manual sync. Access was blocked either way. | Check both the user and the group in AWS after a sensitive removal        |
| **Access depends on correct tags** | A server with the wrong project tag is outside operator control. A server wrongly given the bank's tags would be inside it.            | Restrict who can change tags, and review them regularly                   |
| **Some checks rely on people**     | 10 of the 115 checks cannot be confirmed automatically, including the sign-in experience and token handling.                           | Keep the screenshot evidence, and repeat those checks after major changes |

---

## **Limits of this result**

- This is a lab with one application server, one AWS account, and test users. It was not tested at production scale.
- Revocation was proven on the original build and the first two rebuilds. It was not repeated on the December 12 rebuild, where the test user stayed in the operators group.
- The cost savings from tearing the lab down have not been confirmed against an AWS bill.

---

## **Recommended next steps**

1. **Use the same pattern for other teams:** one Entra group, one AWS permission set, and one set of resource tags per team.
2. **Write an urgent-removal procedure** that covers both the group change and active sessions.
3. **Tear the lab down when it is not in use.** The directory, network gateway, and running server cost money for as long as they exist. The December 12 rebuild was removed the same day, after it was checked.

---

**More detail:** [**README.md**](../README.md) covers the design, evidence, and lessons learned. [**RUNBOOK.md**](RUNBOOK.md) covers build, test, and teardown steps.
