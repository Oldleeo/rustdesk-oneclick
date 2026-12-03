<#
.SYNOPSIS
  Roll back / remove what install.ps1 did.
.EXAMPLE
  .\uninstall.ps1              # restore config backups + firewall default, keep RustDesk installed
  .\uninstall.ps1 -Remove      # also uninstall RustDesk completely
#>
[CmdletBinding()]
param([switch]$Remove)
$ErrorActionPreference = 'Continue'
$RD = Join-Path $env:ProgramFiles 'RustDesk\RustDesk.exe'
$backupDir = Join-Path $env:ProgramData 'rustdesk-oneclick'

# 1) Restore config backups (turns direct IP access off)
$map = @{
  "$env:WINDIR\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config" = $null
  "$env:WINDIR\System32\config\systemprofile\AppData\Roaming\RustDesk\config" = $null
}
foreach ($dir in $map.Keys) {
  $bak = Join-Path $backupDir ("RustDesk2.toml." + ($dir -replace '[\\:]','_') + ".bak")
  if (Test-Path $bak) { Copy-Item $bak (Join-Path $dir 'RustDesk2.toml') -Force; Write-Host "Restored $dir\RustDesk2.toml" }
}

# 2) Firewall back to installer default
Get-NetFirewallRule -DisplayName '*RustDesk*' -ErrorAction SilentlyContinue |
  Where-Object { $_.Direction -eq 'Inbound' } |
  ForEach-Object { Set-NetFirewallRule -Name $_.Name -RemoteAddress Any }

if (Get-Service RustDesk -ErrorAction SilentlyContinue) { Restart-Service RustDesk -Force }

# 3) Optional full uninstall
if ($Remove -and (Test-Path $RD)) {
  Start-Process -FilePath $RD -ArgumentList '--uninstall' -Wait
  Write-Host "RustDesk uninstalled."
}
Write-Host "Rollback done."
