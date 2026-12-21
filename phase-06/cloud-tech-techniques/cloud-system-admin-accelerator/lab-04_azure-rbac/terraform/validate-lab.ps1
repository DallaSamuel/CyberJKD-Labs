param(
    [string]$ResourceGroup = "rg-vmharden-lab",
    [string]$VMName        = "vm-harden01"
)

Write-Host "`n=== RBAC Lab Validation ===" -ForegroundColor Cyan

$vmId = az vm show -g $ResourceGroup -n $VMName --query id -o tsv 2>$null
if (-not $vmId) { throw "VM $VMName not found in $ResourceGroup." }
Write-Host "Scope: $vmId`n"

# Only assignments made directly on the VM (not inherited from subscription/RG)
$assignments = az role assignment list --scope $vmId `
    --query "[?scope=='$vmId'].{role:roleDefinitionName,principal:principalName}" `
    -o json | ConvertFrom-Json

$expected = @(
    @{ Role = "Owner";                       Label = "SysAdmin" },
    @{ Role = "Virtual Machine Contributor"; Label = "SupportTech" },
    @{ Role = "Reader";                      Label = "Auditor" }
)

$allPass = $true
Write-Host "[ Role Assignment Validation ]" -ForegroundColor White
foreach ($e in $expected) {
    $match = $assignments | Where-Object { $_.role -eq $e.Role }
    if ($match) {
        Write-Host "  [PASS] $($e.Role) -> $($match.principal)" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] $($e.Role) not found on $VMName" -ForegroundColor Red
        $allPass = $false
    }
}

# Corrected from the original SOP using Microsoft's built-in role definitions:
# VM Contributor CAN delete the VM, and every role here can READ role assignments.
Write-Host "`n[ Permission Matrix - $VMName scope only ]" -ForegroundColor White
$matrix = @(
    @{ Action = "View VM details";        O = "Yes"; VC = "Yes"; R = "Yes" },
    @{ Action = "Start / stop / restart"; O = "Yes"; VC = "Yes"; R = "No"  },
    @{ Action = "Run command on VM";      O = "Yes"; VC = "Yes"; R = "No"  },
    @{ Action = "Delete VM";              O = "Yes"; VC = "Yes"; R = "No"  },
    @{ Action = "Read role assignments";  O = "Yes"; VC = "Yes"; R = "Yes" },
    @{ Action = "Create role assignment"; O = "Yes"; VC = "No";  R = "No"  }
)
$fmt = "  {0,-26} {1,-8} {2,-16} {3}"
Write-Host ($fmt -f "Action", "Owner", "VM Contributor", "Reader")
Write-Host ($fmt -f "------", "-----", "--------------", "------")
foreach ($row in $matrix) { Write-Host ($fmt -f $row.Action, $row.O, $row.VC, $row.R) }

$overall = if ($allPass) { "ALL PASS" } else { "FAILURES DETECTED" }
$report  = "RBAC Lab Validation Report`nGenerated: $(Get-Date)`n"
$report += "Resource Group: $ResourceGroup`nVM: $VMName`n`n"
$report += $assignments | Format-Table -AutoSize | Out-String
$report += "`nOverall: $overall"
$report | Out-File "./RBAC_Lab_Report.txt" -Encoding UTF8

Write-Host "`nReport exported: RBAC_Lab_Report.txt" -ForegroundColor Cyan
Write-Host "Overall: $overall" -ForegroundColor $(if ($allPass) { "Green" } else { "Red" })
