# Azure VM Hardening - Locked-Down Linux VM with Private Storage Access

![Azure](https://img.shields.io/badge/Azure-Pay--As--You--Go-0078D4?style=flat-square&logo=microsoftazure&logoColor=white)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04%20LTS-E95420?style=flat-square&logo=ubuntu&logoColor=white)
![Private Endpoint](https://img.shields.io/badge/Private%20Endpoint-blob-6E40C9?style=flat-square)
![RBAC](https://img.shields.io/badge/RBAC-least%20privilege-22C55E?style=flat-square)
![Status](https://img.shields.io/badge/Status-Complete-brightgreen?style=flat-square)

| | |
|---|---|
| **Author** | Dalla Samuel (CyberJKD) |
| **Date** | December 15, 2026 |
| **Platform** | Microsoft Azure (Pay-As-You-Go) · South Africa North · Ubuntu Server 24.04 LTS (Standard DS1_v2) |
| **Lab Source** | CyberJKD Roadmap · built alongside AZ-900 prep |
| **Roadmap** | [Phase 03 · Project 01 - Deploy Azure VM + harden it](https://dallasamuel.github.io/CyberJKD-Roadmap) |

---

## At a Glance

> **60-second version for recruiters and hiring managers.** The full build, commands and troubleshooting log follow below.

**What I built:** A Linux VM in Azure that only accepts SSH from one IP address, is hardened inside the OS, and reaches a storage account over a **private endpoint** using a **managed identity** with **read-only** access. The storage account cannot be reached from the internet at all, and account keys are switched off so RBAC is the only way in.

**Why it matters:** "Deploy a VM" is easy. Deploying one that exposes a single port, carries no stored credentials, reaches data privately and holds only the permissions it needs is what a cloud security engineer is actually paid for.

**Walkthrough video:** [Full lab on YouTube](https://youtu.be/4BFGBIVUWlU)

| Result | Detail |
|---|---|
| Inbound exposure | **1 port** (TCP 22) from **1 IP** (/32). Everything else hits `DenyAllInBound` |
| Defense in depth | Subnet NSG **and** host firewall (UFW) **and** hardened sshd |
| Private access | Storage resolves to **10.0.0.5** inside the VNet; the internet gets **403 AuthorizationFailure** |
| Least privilege | Managed identity moved from Contributor to **Reader**: read ✓, write ✗ (tested both) |
| Cost control | $10/month budget with 3 actual-cost alerts + 1 forecast alert, set **before** deploying anything |
| Key lesson | My first storage test "worked" over the **public** endpoint. Checking DNS caught it (see [Troubleshooting Log](#troubleshooting-log)) |

---

## Objective

Deploy a Linux VM in Azure and harden it end to end: restrict network exposure with NSGs, close unused ports, harden the OS, give the VM an identity instead of credentials, and connect it to storage privately, documenting every decision along the way.

## Business Problem This Lab Solves

Most cloud breaches don't need a zero-day. They need an open management port, a storage account reachable from the internet, or a credential with far more access than it should have. Each of those is a configuration choice.

This lab makes those choices deliberately:

- **Exposure:** only the admin's IP can reach the VM, on one port.
- **Credentials:** the VM authenticates as a managed identity, so there is no key or secret on disk to steal.
- **Data path:** storage traffic stays on Microsoft's backbone through a private endpoint. Public network access is off.
- **Blast radius:** if the VM is compromised, the attacker can read one storage account and write nothing.

## Environment

| Component | Detail |
|---|---|
| Subscription | `cyberjkd-labs` (Pay-As-You-Go) |
| Region | South Africa North (closest region to Nigeria, lowest SSH latency) |
| Resource group | `rg-vmharden-lab` |
| Network | `vnet-vmharden` 10.0.0.0/16 · `snet-vm` 10.0.0.0/24 (private subnet) |
| VM | `vm-harden01` · Ubuntu Server 24.04 LTS Gen2 · Standard DS1_v2 (1 vCPU, 3.5 GiB) · Trusted launch |
| Storage | `stvmharden1234` · StorageV2 · Standard LRS |
| Tools | Azure portal, Windows PowerShell (OpenSSH), Azure CLI on the VM |
| Cost | A few cents of compute; see [Key Decisions](#key-decisions-and-why) for the guardrails |

## Key Concepts

### NSG on the subnet vs the NIC
An NSG can sit on a subnet, a NIC, or both. With both, traffic has to pass two rule sets and troubleshooting gets harder. Here the NSG is on the subnet only, and the VM was created with **NIC NSG: None** and **Public inbound ports: None**.

### Defense in depth
No single control is trusted alone. The NSG filters at the network edge, UFW filters on the host, and sshd refuses root and password logins even if a packet gets through.

### Private endpoint and private DNS
A private endpoint gives a PaaS service (here, blob storage) a private IP inside your VNet. The **name** stays the same (`stvmharden1234.blob.core.windows.net`); what changes is the **answer**. Inside the VNet, the private DNS zone `privatelink.blob.core.windows.net` returns 10.0.0.5. On the internet, public DNS returns the public endpoint, which now refuses the connection.

### Managed identity and data-plane RBAC
A system-assigned managed identity is an Entra ID identity tied to the VM's lifecycle. Azure handles its tokens, so nothing secret lives on the VM. **Storage Blob Data** roles control access to the data itself, separately from management roles like Owner or Contributor.

### Shared key access
Storage account keys bypass RBAC completely: anyone with a key has full access. Disabling shared key access makes Entra ID + RBAC the only way to authenticate.

---

## Architecture

![Azure VM hardening architecture](screenshots/architecture-diagram.png)

```
Subscription: cyberjkd-labs   ·   Budget: $10/month (actual 50/80/100 %, forecast 100 %)
└── rg-vmharden-lab  (South Africa North)
    ├── vnet-vmharden  10.0.0.0/16
    │   └── snet-vm  10.0.0.0/24   (private subnet, no default outbound)
    │       ├── nsg-snet-vm  (on the subnet)
    │       │     100   Allow-SSH-MyIP   TCP 22  from <home IP>/32
    │       │     65500 DenyAllInBound
    │       ├── vm-harden01            10.0.0.4   (+ public IP for SSH)
    │       │     Ubuntu 24.04 · Trusted launch · SSH key only · UFW · hardened sshd
    │       │     system-assigned managed identity
    │       └── pe-stvmharden-blob     10.0.0.5   (private endpoint, blob)
    ├── privatelink.blob.core.windows.net   (private DNS zone, linked to vnet-vmharden)
    │     A  stvmharden1234 → 10.0.0.5
    └── stvmharden1234   (StorageV2, LRS)
          public network access: Disabled · shared key access: Disabled
          anonymous blob access: off · TLS 1.2 minimum
          IAM: vm-harden01 identity → Storage Blob Data Reader (this resource only)
```

---

## What Was Built

### Step 0 - Cost guardrail before anything else
- Budget **$10/month** on the billing profile, with alerts at **50 %, 80 %, 100 % of actual cost** and **100 % of forecast cost**, sent to my email.
- A second $10 budget (50 % alert) on the new subscription.

![Budget alerts](screenshots/01-budget-alerts.png)

### Step 1 - Resource group and network
- Resource group `rg-vmharden-lab` in South Africa North.
- VNet `vnet-vmharden` (10.0.0.0/16) with subnet `snet-vm` (10.0.0.0/24).
- **Bastion, Azure Firewall and DDoS Protection left off** (all three cost money and aren't needed for one lab VM).
- The portal's new default **private subnet** was kept on: no hidden default outbound internet access.

### Step 2 - NSG on the subnet
- `nsg-snet-vm` created and associated with `snet-vm`.
- One custom inbound rule: **priority 100, `Allow-SSH-MyIP`, TCP 22, source = my public IP /32**.
- The default `DenyAllInBound` (65500) blocks everything else.

![NSG inbound rules](screenshots/02-nsg-inbound-rules.png)

### Step 3 - The VM
| Setting | Value | Why |
|---|---|---|
| Image | Ubuntu Server 24.04 LTS (Gen2) | Current LTS, long support window |
| Security type | Trusted launch (Secure Boot + vTPM) | Blocks boot-level rootkits |
| Authentication | SSH public key (RSA), user `azureuser` | No passwords to brute-force |
| Public inbound ports | None | The subnet NSG controls access |
| NIC NSG | None | One NSG, one place to troubleshoot |
| OS disk | Standard SSD LRS, delete with VM | Cheaper than Premium for a lab |
| Managed identity | System-assigned, on | Credential-free access to storage |
| Auto-shutdown | 19:00 WAT | Stops forgotten compute charges |

![VM networking tab using the right VNet](screenshots/03-vm-networking-tab.png)

### Step 4 - Connect over SSH (Windows PowerShell)
```powershell
mkdir $HOME\.ssh -Force
Move-Item $HOME\Downloads\vm-harden01_key.pem $HOME\.ssh\
icacls $HOME\.ssh\vm-harden01_key.pem /inheritance:r /grant:r "$($env:USERNAME):(R)"
ssh -i $HOME\.ssh\vm-harden01_key.pem azureuser@<VM-PUBLIC-IP>
```

### Step 5 - Harden inside the VM
```bash
sudo apt update && sudo apt upgrade -y
sudo ss -tulpn                      # what is listening?

sudo tee /etc/ssh/sshd_config.d/99-harden.conf > /dev/null <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
MaxAuthTries 3
X11Forwarding no
EOF
sudo sshd -t && sudo systemctl restart ssh

sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp
sudo ufw enable

systemctl status unattended-upgrades --no-pager
ls /var/run/reboot-required          # no file = no reboot needed
```

**Result:** `sshd` on port 22 is the only service listening on an external interface. Everything else (`systemd-resolved`, `chronyd`) listens on loopback only, plus the DHCP client on UDP 68, which the VM needs. There was nothing to disable.

![ss, sshd -T and UFW output](screenshots/04-vm-hardening-ss-sshd-ufw.png)

![unattended-upgrades active](screenshots/05-unattended-upgrades.png)

### Step 6 - Storage with private access only
- `stvmharden1234`: StorageV2, Standard, **LRS**, South Africa North.
- **Public network access: Disabled.**
- Private endpoint `pe-stvmharden-blob` (sub-resource **blob**) in `snet-vm`, integrated with the private DNS zone `privatelink.blob.core.windows.net`. It received **10.0.0.5**.

![Public network access disabled](screenshots/07-public-access-disabled.png)

![Private endpoint review](screenshots/09-private-endpoint-review.png)

### Step 7 - Managed identity and least privilege
1. Gave the VM's identity **Storage Blob Data Contributor** on the storage account only, so it could create a container and upload a test file.
2. Tested, then **removed Contributor and assigned Storage Blob Data Reader**.
3. Retested: read works, write is denied.

```bash
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
az login --identity

az storage container create --account-name stvmharden1234 --name labdata --auth-mode login
az storage blob upload --account-name stvmharden1234 --container-name labdata \
    --name test.txt --file test.txt --auth-mode login

# after swapping to Reader
az storage blob download --account-name stvmharden1234 --container-name labdata \
    --name test.txt --file downloaded.txt --auth-mode login     # works
az storage blob upload --account-name stvmharden1234 --container-name labdata \
    --name test3.txt --file test3.txt --auth-mode login         # denied
```

![IAM shows Reader only](screenshots/13-iam-reader-only.png)

### Step 7b - Close the key-based back door
**Configuration → Allow storage account key access: Disabled**, and **Default to Microsoft Entra authorization in the Azure portal: Enabled** (so the portal's Storage browser keeps working without keys). Verified defaults: secure transfer on, anonymous blob access off, minimum TLS 1.2.

![Key access disabled](screenshots/15-key-access-disabled.png)

### Step 8 - Wrap-up
Auto-shutdown confirmed, then **Stop (deallocate)**. The VM is kept (deallocated) for the next RBAC lab. Deallocating stops compute charges; the disk, static public IP, private endpoint and storage keep billing until deleted.

---

## Verification

| Test | Where | Expected | Result |
|---|---|---|---|
| SSH from my IP | Laptop | Connects with key | ✅ |
| Listening services | `ss -tulpn` | Only sshd on an external interface | ✅ |
| sshd effective config | `sshd -T` | root no, passwords no, MaxAuthTries 3, X11 no | ✅ |
| Host firewall | `ufw status verbose` | deny incoming, allow 22/tcp | ✅ |
| DNS inside VNet | `nslookup` on VM | `privatelink` alias → 10.0.0.5 | ✅ |
| DNS on the internet | `nslookup` on laptop | public IP 20.209.131.33 | ✅ |
| Storage from internet | `curl` on laptop | 403 AuthorizationFailure | ✅ |
| Read as Reader | VM | file contents returned | ✅ |
| Write as Reader | VM | permission denied | ✅ |

![VM resolves the private IP](screenshots/10-vm-resolves-private-ip.png)

![Laptop gets 403](screenshots/11-laptop-403.png)

![Write allowed as Contributor](screenshots/12-write-allowed-contributor.png)

![Write denied as Reader](screenshots/14-write-denied-reader.png)

## Verification Checklist

- [x] Budget and alerts created before any resource
- [x] NSG on the subnet, SSH from one /32 only, default deny everything else
- [x] VM: Trusted launch, SSH key only, no public inbound ports, no NIC NSG
- [x] OS patched, no reboot pending, unattended security updates on
- [x] sshd hardened and verified with `sshd -T`
- [x] UFW enabled (defense in depth behind the NSG)
- [x] Storage public network access disabled
- [x] Private endpoint + private DNS working (10.0.0.5 inside, 403 outside)
- [x] Managed identity reduced from Contributor to Reader, both states tested
- [x] Shared key access disabled
- [x] Auto-shutdown on, VM deallocated
- [x] Full walkthrough recorded and published on YouTube

---

## Troubleshooting Log

The mistakes are part of the lab. Each one was caught by checking, not assuming.

**1. The VM wizard tried to create its own VNet.** The review page showed `(new) vnet-southafricanorth-1` instead of `vnet-vmharden`. The VM would have landed in a subnet with **no NSG**. Caught on the Review + create page and fixed on the Networking tab before clicking Create. *Lesson: read the review page line by line.*

**2. My first storage test "worked" for the wrong reason.** The storage account was created with public access still enabled and no private endpoint. The upload succeeded, but `nslookup` showed:

```
stvmharden1234.blob.core.windows.net  canonical name = blob.jnb24prdstr03a.store.core.windows.net
Address: 20.209.131.33        <- public endpoint
```

![First test went over the public endpoint](screenshots/06-first-test-public-ip.png)

Fix, in order: disabled public network access (the VM was immediately **blocked**, which proved the public path was closed), then added the private endpoint. After `sudo resolvectl flush-caches`, the name resolved through `privatelink` to **10.0.0.5** and access worked again.

![VM blocked after public access was disabled](screenshots/08-vm-blocked-public-path.png)

*Lesson: a successful request doesn't prove the request took the path you intended. Check DNS.*

**3. Write still worked right after switching to Reader.** The swap had barely happened when I tested. Azure RBAC changes take a few minutes (up to about 10) to apply. A few minutes later the same command was denied. *Lesson: test least privilege after propagation, and test both the allowed and the denied action.*

**4. Auto-shutdown time zone.** The wizard defaulted to Central America Standard Time. 13:00 there is 19:00 WAT, so the schedule was correct but confusing. Documented as 19:00 WAT.

**5. Lost access to the old lab subscription.** The email behind my previous Azure account was deleted, so this lab runs in a new Pay-As-You-Go subscription under my main account. That's why the budget went in first.

---

## Key Decisions and Why

**Why the budget came first.** Pay-As-You-Go charges a real card. A forecast alert warns before the money is spent, which an actual-cost alert can't do.

**Why South Africa North.** Closest Azure region to me, so SSH is responsive. It costs slightly more than East US, which doesn't matter for a lab measured in hours.

**Why the NSG on the subnet, not the NIC.** Any future VM in `snet-vm` inherits the same rules, and there is one place to look when traffic is blocked.

**Why UFW when the NSG already filters.** If the NSG is ever misconfigured (a wide rule, a removed association), the host still defaults to deny. UFW allows 22 from anywhere because my home IP rotates; the /32 restriction lives in the NSG.

**Why a managed identity instead of a connection string.** A connection string or account key on disk is a credential an attacker can copy. A managed identity has nothing to copy, and its access is visible and revocable in IAM.

**Why Contributor first, then Reader.** The VM needed write access once to create test data. Leaving it there would violate least privilege, and demonstrating the change (write works, then is denied) proves the control instead of asserting it.

**Why disable shared key access.** RBAC means nothing if anyone with an account key can bypass it.

**Why LRS.** Cheapest redundancy option, fine for throwaway test data. See production changes below.

## What I Would Change for Production

| Lab setup | Production reality |
|---|---|
| Public IP + SSH from home IP | No public IP. **Azure Bastion** or **Just-In-Time VM access** (Defender for Cloud), or Entra ID login for Linux |
| Standard DS1_v2 (retires 5/1/2028, per the portal banner) | A current-generation size, so there's no forced migration later |
| One NSG rule by hand | NSG rules, private endpoint and RBAC in **Terraform**, reviewed through a pipeline |
| Contributor → Reader by hand | Role assignments in code, with access reviews; a **user-assigned** identity if several VMs share the same access |
| Logs stay on the VM | Diagnostic settings to **Log Analytics**; alerts on NSG changes, role assignments and denied storage requests |
| LRS storage | ZRS or GRS depending on recovery needs; soft delete and versioning on |
| Manual patch check | **Azure Update Manager** with maintenance windows (Phase 06 · AUM Lab) |
| Policy by intent | **Azure Policy** to deny storage accounts with public access and VMs without Trusted launch |

## Connection to Roadmap

- **Phase 03 · Project 01** - Deploy Azure VM + harden it (this lab)
- **AZ-900** - built alongside exam prep: NSGs, IaaS shared responsibility, public vs private endpoints, Entra ID, RBAC, budgets
- **Phase 06 · RBAC Access Control Lab** - next lab reuses this VM for role assignments, scope and least-privilege design
- **AZ-104 / AZ-500** - private endpoints, managed identities and storage security are core exam domains

---

🌐 Full roadmap: [dallasamuel.github.io/CyberJKD-Roadmap](https://dallasamuel.github.io/CyberJKD-Roadmap)

🔗 All labs: [github.com/DallaSamuel/CyberJKD-Labs](https://github.com/DallaSamuel/CyberJKD-Labs)

🎥 Full walkthrough: [youtu.be/4BFGBIVUWlU](https://youtu.be/4BFGBIVUWlU)

## References

- [Azure network security groups overview](https://learn.microsoft.com/en-us/azure/virtual-network/network-security-groups-overview)
- [What is a private endpoint?](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-overview)
- [Azure Private Endpoint DNS configuration](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-dns)
- [Managed identities for Azure resources](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)
- [Prevent Shared Key authorization for a storage account](https://learn.microsoft.com/en-us/azure/storage/common/shared-key-authorization-prevent)
- [Trusted launch for Azure VMs](https://learn.microsoft.com/en-us/azure/virtual-machines/trusted-launch)
- [Default outbound access in Azure](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/default-outbound-access)

---

*CyberJKD - Becoming dangerous through fundamentals. 🔒*
