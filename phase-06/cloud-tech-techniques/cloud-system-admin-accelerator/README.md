# Azure RBAC Lab - 3 Personas, 3 Roles, Scoped to One VM

![Terraform](https://img.shields.io/badge/Terraform-v1.17.3-844FBA?style=flat-square&logo=terraform)
![azurerm](https://img.shields.io/badge/azurerm-3.117.1-844FBA?style=flat-square)
![Azure CLI](https://img.shields.io/badge/Azure%20CLI-2.94.1-0078D4?style=flat-square&logo=microsoftazure)
![Azure](https://img.shields.io/badge/Azure-southafricanorth-0078D4?style=flat-square&logo=microsoftazure)
![Validation](https://img.shields.io/badge/validate--lab.ps1-ALL%20PASS-brightgreen?style=flat-square)
![Status](https://img.shields.io/badge/Status-Complete-brightgreen?style=flat-square)

| | |
|---|---|
| **Author** | Dalla Samuel (CyberJKD) |
| **Date** | December 19, 2026 |
| **Platform** | Microsoft Azure (Pay-As-You-Go) |
| **Course** | Cloud System Admin Accelerator - Cloud Tech Techniques (SOP RBAC-LAB-002) |
| **Roadmap** | Phase 06 · Cloud Tech Techniques · Cloud System Admin Accelerator |

---

## At a Glance

> **60-second version for recruiters and hiring managers.** The full build log, evidence and review notes follow below.

**What I built:** Three Entra ID test users (SysAdmin, SupportTech, Auditor), each given a different built-in Azure role with Terraform, scoped to **one VM's resource ID**, not the resource group. Then I logged in as each person and proved what they can and can't do.

**Why it matters:** A help desk tech can restart a server without being able to hand themselves more access. An auditor can see everything and touch nothing. Even the "Owner" can't see anything outside the one VM they own.

**What I found:** The course SOP got two permissions wrong. I checked them against Microsoft's built-in role definitions, then proved it live (see [SOP Corrections](#sop-corrections)).

| Test (logged in as the persona) | Expected | Result |
|---|---|---|
| Auditor: view VM | Allowed | **Allowed** (Standard_DS1_v2) |
| Auditor: start VM | Denied | **AuthorizationFailed** on `virtualMachines/start/action` |
| SupportTech: start + deallocate VM | Allowed | **Allowed** |
| SupportTech: read role assignments | SOP said denied | **Allowed** (SOP was wrong) |
| SupportTech: grant itself Owner | Denied | **AuthorizationFailed** on `roleAssignments/write` |
| SysAdmin: grant and remove roles on the VM | Allowed | **Allowed** (by accident, see Troubleshooting #4) |
| SysAdmin: list storage accounts in the same RG | Denied | **AuthorizationFailed** on `storageAccounts/read` |

### Architecture

![Architecture diagram](images/11-architecture-diagram.png)

```mermaid
flowchart LR
    OP["Operator workstation<br/>Terraform + Azure CLI"] -->|terraform apply| VM

    SA["lab-sysadmin"] -->|Owner| VM
    ST["lab-supporttech"] -->|Virtual Machine Contributor| VM
    AU["lab-auditor"] -->|Reader| VM

    subgraph SUB["Subscription: cyberjkd-labs"]
        subgraph RG["rg-vmharden-lab · no role assignments at this level"]
            VM["vm-harden01<br/>the only scope"]
            NET["vnet + NSG"]
            STG["storage account"]
            PE["private endpoint + DNS"]
        end
    end
```

### Replicate it

```powershell
cd terraform
Copy-Item terraform.tfvars.example terraform.tfvars   # paste in your 3 Object IDs
terraform init
terraform plan        # must say: 3 to add, 0 to change, 0 to destroy
terraform apply
powershell -ExecutionPolicy Bypass -File .\validate-lab.ps1
# ...test as each persona, then:
terraform destroy
```

---

## Objective

Control **who can manage a VM from Azure**, separate from who can log into it. Give three personas exactly the access their job needs on a single VM, deploy it as code, then prove every allow and every deny by logging in as each persona.

## Business Problem

Lab 1 (Phase 03) hardened `vm-harden01` from the network and OS side. But anyone with a portal login and the wrong role could still stop it, delete it, or give themselves more access. This lab solves that at the control plane:

- **SysAdmin** needs full control of the server, including deciding who else gets access.
- **SupportTech** needs to bring the server back when it's down (start, restart), but must never be able to escalate their own access.
- **Auditor** needs to see the server for compliance reports and must not be able to change anything.

## Environment

| Component | Value |
|---|---|
| Target | `vm-harden01` in `rg-vmharden-lab` (built in [Phase 03 · Lab 01](../../../../phase-03/project-01-azure-vm-hardening)) |
| Region | South Africa North |
| Identities | 3 Entra ID cloud users: `lab-sysadmin`, `lab-supporttech`, `lab-auditor` |
| IaC | Terraform 1.17.3, azurerm provider 3.117.1, local state (gitignored) |
| Tooling | Azure CLI 2.94.1, Windows PowerShell 5.1 |
| New infrastructure | **None.** 3 role assignments only. Role assignments are free. |

## Key Concepts

- **RBAC vs OS permissions:** RBAC controls the Azure Resource Manager control plane (start, stop, delete, configure, grant access). SSH keys and OS users control what happens *inside* the VM. They are separate layers and both need locking down.
- **Scope is the whole game:** A role assigned on a resource group applies to everything in it. A role assigned on the VM's resource ID applies to that VM only. The `scope` line in `rbac.tf` is the most important line in the lab.
- **Data sources:** `data "azurerm_virtual_machine"` reads Lab 1's VM without managing it. Lab 2's `terraform destroy` can never delete Lab 1's VM.
- **Object IDs, not emails:** Role assignments bind to the immutable Entra Object ID. UPNs can change, Object IDs don't.
- **`terraform apply` succeeding is not the same as access being live:** RBAC propagation is a separate system, so `validate-lab.ps1` queries the live assignments.

## SOP Corrections

The course SOP made two claims about **Virtual Machine Contributor** that don't match Microsoft's published built-in role definition (role ID `9980e02c-c2be-4d73-94e8-173b1dc7cf3c`):

| SOP claim | What the role definition says | Proven live |
|---|---|---|
| "Cannot delete the VM" | Includes `Microsoft.Compute/virtualMachines/*`, which covers delete | Not tested destructively; confirmed from the definition |
| SupportTech gets AuthorizationFailed on `az role assignment list` | Includes `Microsoft.Authorization/*/read`, so it can read assignments | **Yes:** the list returned all 3 roles |
| (implied) Can't manage RBAC | Correct: there is no `roleAssignments/write` | **Yes:** `create` returned AuthorizationFailed |

I updated the permission matrix in `validate-lab.ps1` and the test in Step 7 to match. **Takeaway:** "VM Contributor" is not a safe help desk role if the requirement is "can restart but can't destroy". That needs a custom role (see [What I'd Change for Production](#what-id-change-for-production)).

## Exercises

### Step 0 - Tooling and login
Installed Azure CLI and Terraform with `winget`, then logged in. Three issues came up here (Troubleshooting #1 and #2).

```powershell
winget install -e --id Microsoft.AzureCLI
winget install -e --id Hashicorp.Terraform
az login --tenant <TENANT_ID>
```

### Step 1 - Create the 3 test users
Created with the CLI instead of the portal. `--force-change-password-next-sign-in false` stops the first CLI login getting blocked by a password change. Each user then signed in once in a separate browser session to register MFA (Troubleshooting #3).

```powershell
$domain = az rest --method get --url "https://graph.microsoft.com/v1.0/domains" --query "value[?isDefault].id" -o tsv
az ad user create --display-name "Lab SysAdmin"    --user-principal-name "lab-sysadmin@$domain"    --password $pw --force-change-password-next-sign-in false
az ad user create --display-name "Lab SupportTech" --user-principal-name "lab-supporttech@$domain" --password $pw --force-change-password-next-sign-in false
az ad user create --display-name "Lab Auditor"     --user-principal-name "lab-auditor@$domain"     --password $pw --force-change-password-next-sign-in false
```

![Test users created](images/01-test-users-created.png)

### Step 2 - Configure and plan
The `az ad user create` output already contains each user's `id` (the Object ID), so those went straight into `terraform.tfvars` without running the lookup script. The plan has to show exactly **3 to add**. Anything more means the resource group or VM name doesn't match Lab 1.

![Provider registration skipped, plan running](images/02-skip-registration-and-plan.png)
![Plan: 3 to add, 0 to change, 0 to destroy](images/03-plan-3-to-add.png)

### Step 3 - Apply and validate

![Apply complete](images/04-terraform-apply-complete.png)
![validate-lab.ps1: ALL PASS](images/05-validate-all-pass.png)

### Step 4 - Test as each persona
Each persona got its own `AZURE_CONFIG_DIR`, so logging in as a test user never overwrote my own CLI session.

```powershell
$env:AZURE_CONFIG_DIR = "$HOME\.azure-auditor"
az login --tenant <TENANT_ID>
az account show --query user.name -o tsv     # always confirm WHO you are first
```

**Auditor (Reader):** can view the VM, gets AuthorizationFailed on start.

![Auditor: view allowed, start denied](images/06-auditor-read-ok-start-denied.png)

**SysAdmin (Owner):** logged into the wrong account by mistake and granted SupportTech the Owner role (Troubleshooting #4). Removed it, then proved the Owner of the VM still can't see the storage account in the same resource group.

![Wrong persona: Owner granted Owner](images/07-wrong-persona-owner-grants-owner.png)
![Extra Owner removed, SysAdmin denied on storage](images/08-extra-owner-removed-sysadmin-scope-denied.png)

**SupportTech (VM Contributor):** starts and deallocates the VM, can read role assignments, but can't grant itself Owner.

![SupportTech: escalation denied](images/09-supporttech-escalation-denied.png)

### Step 5 - Teardown
Removed the 3 role assignments, deleted the 3 test users, deleted the per-persona CLI folders, and confirmed the VM was deallocated.

![terraform destroy complete](images/10-terraform-destroy-complete.png)

## Terraform Configuration

All files are in [`terraform/`](terraform):

| File | Purpose |
|---|---|
| `versions.tf` | azurerm `~> 3.0`, local state, `skip_provider_registration = true` |
| `variables.tf` | RG and VM names (default to Lab 1), 3 Object IDs with **no defaults** so a missing ID fails loudly |
| `data.tf` | Reads `rg-vmharden-lab` and `vm-harden01` without managing them |
| `rbac.tf` | The 3 role assignments, each with `scope = data.azurerm_virtual_machine.vm.id` |
| `outputs.tf` | VM ID (the scope) and the assignment IDs (sensitive) |
| `validate-lab.ps1` | Queries live assignments on the VM, prints PASS/FAIL and the corrected permission matrix, exports `RBAC_Lab_Report.txt` |
| `scripts/01-get-object-ids.ps1` | UPN to Object ID lookup |

## Command Reference

```powershell
# Deploy
terraform init; terraform plan; terraform apply

# Validate live RBAC (not just Terraform state)
powershell -ExecutionPolicy Bypass -File .\validate-lab.ps1
az role assignment list --scope $vm --query "[].{role:roleDefinitionName,who:principalName}" -o table

# Check what a built-in role actually allows (how the SOP errors were found)
az role definition list --name "Virtual Machine Contributor" --query "[].permissions[].actions" -o json

# Persona isolation
$env:AZURE_CONFIG_DIR = "$HOME\.azure-<persona>"; az login --tenant <TENANT_ID>
Remove-Item Env:AZURE_CONFIG_DIR

# Teardown
terraform destroy
az ad user delete --id lab-<persona>@<domain>
```

## Verification Checklist

- [x] `terraform plan` showed exactly 3 to add, 0 to change, 0 to destroy
- [x] All 3 assignments scoped to the VM resource ID, none at the RG or subscription
- [x] `validate-lab.ps1`: 3 × PASS, ALL PASS, report exported
- [x] Auditor: view allowed, start denied
- [x] SupportTech: start/deallocate allowed, `roleAssignments/write` denied
- [x] SysAdmin: role management on the VM allowed, storage account in the same RG denied
- [x] Unplanned Owner grant found and removed, back to exactly 3 assignments
- [x] `terraform destroy`: 3 destroyed, test users deleted, VM deallocated

## Troubleshooting Log

**1. `az login` crashed with `Decryption failed: Key not valid for use in specified state`.** A token cache from an old Azure CLI install (`%USERPROFILE%\.azure`) was encrypted with a key Windows could no longer use. Renamed the folder to `.azure-old` (renamed, not deleted, so nothing was lost) and logged in fresh.

**2. Login succeeded but "No subscriptions found".** The tenant requires MFA (`AADSTS50076`), and the default login flow didn't complete it for the tenant that owns the subscription. `az login --tenant <TENANT_ID>` forced the MFA prompt against the right directory and the subscription appeared.

**3. No phone available for the test users' MFA.** Used the "I want to use a different authenticator app" option and a TOTP browser extension. The QR code wasn't recognized, so I used **"Can't scan the QR code?"** and entered the secret key manually.

**4. Logged in as the wrong persona, and the Owner granted Owner.** In the SupportTech test, I signed in as `lab-sysadmin` instead. The `role assignment create` that was meant to fail **succeeded**, giving SupportTech Owner on the VM. I spotted it from `updatedBy` in the output (lab-sysadmin's Object ID), deleted the extra assignment by ID, confirmed the list was back to exactly 3, and re-ran the test after checking `az account show` first. That accidental test proved Owner's power to delegate. **Lesson:** always print who you are before you test permissions.

**5. `terraform plan` failed registering about 70 resource providers.** azurerm 3.x tries to register every provider it supports on first run, and a flaky connection reset those calls (`connection may have been reset`, `no such host`). This lab only needs Compute and Authorization, and both were already registered, so I set `skip_provider_registration = true`. The plan then finished in seconds.

**6. `terraform init` said "empty directory".** Extracting the zip created a nested `rbac-lab-terraform\rbac-lab-terraform` folder. I found the real path with `Get-ChildItem -Recurse -Filter rbac.tf`, moved `terraform.tfvars` into it, and re-ran init there.

## Key Decisions

| Decision | Why |
|---|---|
| Scope every role to the VM resource ID | Smallest blast radius. A compromised SupportTech account can't touch the VNet, NSG or storage. |
| Reuse Lab 1's VM via data sources | No new infrastructure, no new cost, and Lab 2 can't destroy Lab 1. |
| Local state instead of the SOP's remote backend | Lab 1 was built in the portal, so there was no state storage account to reuse. For 3 free resources, local state (gitignored) was the honest choice. |
| No defaults on the Object ID variables | Terraform errors if an ID is missing instead of assigning a role to a placeholder. |
| Separate `AZURE_CONFIG_DIR` per persona | Testing as a user never touches the admin's own login. |
| VM left deallocated, started by SupportTech as a test | The "can start" test doubled as cost control. |

## What I'd Change for Production

| This lab | Production |
|---|---|
| Virtual Machine Contributor for help desk | **Custom role** with only `read`, `start/action`, `restart/action`, `deallocate/action`, so no delete |
| Roles assigned to individual users | Roles assigned to **Entra groups** (for example `GG-VM-Operators`), with people added and removed through the group |
| Standing Owner on the VM | **PIM** (Privileged Identity Management): eligible, time-limited, approval-based activation |
| Owner for "full control" | **Contributor + User Access Administrator**, split, or Role Based Access Control Administrator with conditions on which roles it can grant |
| One shared test password | No passwords at all in automation: managed identities or workload identity federation |
| Local Terraform state | Remote state in a locked-down storage account with state locking |
| MFA via security defaults | **Conditional Access** policies, phishing-resistant MFA for admin roles |
| Manual test logins | Scheduled access reviews, plus Azure Policy or an alert on new Owner assignments |

## Connection to Roadmap

This lab sits under **Phase 06 - Cloud Tech Techniques - Cloud System Admin Accelerator** of the [CyberJKD Roadmap](https://dallasamuel.github.io/CyberJKD-Roadmap). Repo path: `phase-06/cloud-tech-techniques/cloud-system-admin-accelerator/lab-04_azure-rbac/`.

The original SOP built on the NTFS lab's `FS01`. That environment was in an Azure account I no longer have access to, so this version targets the VM hardened in Phase 03 · Lab 01 instead. Same RBAC model, same tests, different server.

Related labs:
- **[Phase 03 · Lab 01 · Azure VM Hardening](../../../../phase-03/project-01-azure-vm-hardening)** - the VM this lab locks down at the control plane
- **[Lab 03 · NTFS File Server](../lab-03_ntfs-file-server)** - the OS-level permissions half of the same story (NTFS inside the VM, RBAC outside it)
- **[Lab 01 · Terraform AD DC](../lab-01_terraform-ad-dc)** - the Terraform workflow this lab reuses

---

🌐 Full roadmap: [dallasamuel.github.io/CyberJKD-Roadmap](https://dallasamuel.github.io/CyberJKD-Roadmap)

🔗 All labs: [github.com/DallaSamuel/CyberJKD-Labs](https://github.com/DallaSamuel/CyberJKD-Labs)

---

*CyberJKD - Becoming dangerous through fundamentals. 🔒*
