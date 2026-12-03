<#
.SYNOPSIS
  RustDesk one-click deploy for Windows 10/11 (unattended access + optional Tailscale direct-IP backup).

.DESCRIPTION
  1. Downloads the latest official RustDesk x86_64 installer from GitHub Releases and verifies its size.
  2. Silent install (the installer process never exits on its own; this script verifies by service state instead).
  3. Sets a permanent password for unattended access.
  4. (Default) Enables "direct IP access" on port 21118.
  5. (Default) Restricts inbound firewall to LocalSubnet + 100.64.0.0/10 (Tailscale), so 21118 is not exposed on public IPv6.
  6. Prints the device ID and a summary.

.EXAMPLE
  # Interactive (asks for the password, input hidden)
  powershell -ExecutionPolicy Bypass -File .\install.ps1

.EXAMPLE
  # One-liner from GitHub (run in an elevated PowerShell)
  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/Oldleeo/rustdesk-oneclick/main/scripts/install.ps1)))

.EXAMPLE
  # For AI agents (non-interactive)
  .\install.ps1 -Password 'Your-Strong-Pass-123' -Quiet
#>
[CmdletBinding()]
param(
  [string]$Password,
  [switch]$NoDirectAccess,          # skip enabling direct IP access (port 21118)
  [switch]$NoFirewallRestrict,      # keep installer default inbound rule (NOT recommended)
  [int]$DirectPort = 21118,
  [int]$InstallTimeoutSec = 300,
  [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Say($msg, $color = 'Cyan') { Write-Host "[rustdesk-oneclick] $msg" -ForegroundColor $color }
function Fail($msg) { Write-Host "[rustdesk-oneclick] FAIL: $msg" -ForegroundColor Red; exit 1 }

# --- 0. Preconditions -------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Fail "Please run PowerShell as Administrator." }
if (-not [Environment]::Is64BitOperatingSystem) { Fail "Only 64-bit Windows is supported by this script." }

if (-not $Password) {
  if ($Quiet) { Fail "-Password is required with -Quiet." }
  $sec = Read-Host "Set a permanent RustDesk password (min 8 chars)" -AsSecureString
  $Password = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}
if ($Password.Length -lt 8) { Fail "Password must be at least 8 characters." }

$RD = Join-Path $env:ProgramFiles 'RustDesk\RustDesk.exe'

# --- 1. Download (skip if already installed) ---------------------------------
if (Test-Path $RD) {
  Say "RustDesk already installed at $RD - skipping download/install." 'Yellow'
} else {
  Say "Querying latest release from GitHub..."
  $rel   = Invoke-RestMethod -Uri 'https://api.github.com/repos/rustdesk/rustdesk/releases/latest' -Headers @{ 'User-Agent' = 'rustdesk-oneclick' }
  $asset = $rel.assets | Where-Object { $_.name -match 'x86_64' -and $_.name -match '\.exe$' } | Select-Object -First 1
  if (-not $asset) { Fail "No x86_64 .exe asset in release $($rel.tag_name)." }
  $dest = Join-Path $env:TEMP $asset.name
  Say "Downloading $($asset.name) ($([math]::Round($asset.size/1MB,1)) MB)..."
  Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $dest -UseBasicParsing
  if ((Get-Item $dest).Length -ne $asset.size) { Fail "Size mismatch - download corrupted." }
  Say "Download verified ($($asset.size) bytes)." 'Green'

  # --- 2. Silent install ----------------------------------------------------
  # NOTE: --silent-install does NOT exit after finishing. Never wait on it; poll the service instead.
  Say "Installing silently..."
  Start-Process -FilePath $dest -ArgumentList '--silent-install' -WindowStyle Hidden | Out-Null
  $deadline = (Get-Date).AddSeconds($InstallTimeoutSec)
  do {
    Start-Sleep -Seconds 3
    $svc = Get-Service -Name RustDesk -ErrorAction SilentlyContinue
  } until (((Test-Path $RD) -and $svc -and $svc.Status -eq 'Running') -or (Get-Date) -gt $deadline)
  if (-not (Test-Path $RD))  { Fail "RustDesk.exe not found after install." }
  if (-not $svc)             { Fail "RustDesk service not registered." }
  Say "Installed. Service is $($svc.Status)." 'Green'
}

Set-Service -Name RustDesk -StartupType Automatic
if ((Get-Service RustDesk).Status -ne 'Running') { Start-Service RustDesk }

# --- 3. Permanent password --------------------------------------------------
Say "Setting permanent password..."
$out = & $RD --password $Password 2>&1 | Out-String
if ($out -notmatch 'Done') { Say "Password command output: $($out.Trim())" 'Yellow' }

# --- 4. Direct IP access ----------------------------------------------------
if (-not $NoDirectAccess) {
  Say "Enabling direct IP access on port $DirectPort..."
  $cfgDirs = @(
    "$env:WINDIR\ServiceProfiles\LocalService\AppData\Roaming\RustDesk\config",
    "$env:WINDIR\System32\config\systemprofile\AppData\Roaming\RustDesk\config"
  ) | Where-Object { Test-Path $_ }
  if (-not $cfgDirs) { Fail "Service config folder not found." }

  $backupDir = Join-Path $env:ProgramData 'rustdesk-oneclick'
  New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

  foreach ($dir in $cfgDirs) {
    $toml = Join-Path $dir 'RustDesk2.toml'
    if (-not (Test-Path $toml)) { [IO.File]::WriteAllText($toml, "[options]`r`n", (New-Object Text.UTF8Encoding($false))) }
    $bak = Join-Path $backupDir ("RustDesk2.toml." + ($dir -replace '[\\:]','_') + ".bak")
    if (-not (Test-Path $bak)) { Copy-Item $toml $bak }

    $old = @(Get-Content $toml | Where-Object { $_ -notmatch '^\s*(direct-server|direct-access-port)\s*=' })
    $new = @("direct-server = 'Y'", "direct-access-port = '$DirectPort'")
    $out = New-Object System.Collections.Generic.List[string]
    $inserted = $false
    foreach ($l in $old) {
      $out.Add([string]$l)
      if (-not $inserted -and $l.Trim() -eq '[options]') { foreach ($n in $new) { $out.Add($n) }; $inserted = $true }
    }
    if (-not $inserted) { $out.Add(''); $out.Add('[options]'); foreach ($n in $new) { $out.Add($n) } }
    # RustDesk reads UTF-8 without BOM
    [IO.File]::WriteAllLines($toml, $out.ToArray(), (New-Object Text.UTF8Encoding($false)))
  }
  Restart-Service RustDesk -Force
  Start-Sleep -Seconds 5
  $listen = Get-NetTCPConnection -LocalPort $DirectPort -State Listen -ErrorAction SilentlyContinue
  if ($listen) { Say "Port $DirectPort is listening." 'Green' } else { Say "Port $DirectPort not listening yet (may need a few more seconds)." 'Yellow' }
}

# --- 5. Firewall ------------------------------------------------------------
if (-not $NoFirewallRestrict) {
  Say "Restricting inbound firewall to LocalSubnet + 100.64.0.0/10 (Tailscale)..."
  $rules = Get-NetFirewallRule -DisplayName '*RustDesk*' -ErrorAction SilentlyContinue | Where-Object { $_.Direction -eq 'Inbound' }
  if (-not $rules) {
    New-NetFirewallRule -DisplayName 'RustDesk Service' -Direction Inbound -Action Allow -Program $RD `
      -RemoteAddress @('LocalSubnet','100.64.0.0/10') | Out-Null
  } else {
    foreach ($r in $rules) { Set-NetFirewallRule -Name $r.Name -RemoteAddress @('LocalSubnet','100.64.0.0/10') }
  }
  Say "Firewall tightened (outbound unchanged - needed to register with the relay)." 'Green'
}

# --- 6. Summary -------------------------------------------------------------
$id = (& $RD --get-id 2>&1 | Out-String).Trim()
$ts = $null
$tsExe = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
if (Test-Path $tsExe) { $ts = (& $tsExe ip -4 2>$null | Select-Object -First 1) }

Write-Host ""
Write-Host "==================== RustDesk ready ====================" -ForegroundColor Green
Write-Host (" Device ID        : {0}" -f $id)
Write-Host (" Service          : {0} / {1}" -f (Get-Service RustDesk).Status, (Get-CimInstance Win32_Service -Filter "Name='RustDesk'").StartMode)
Write-Host (" Password         : set (not shown)")
if (-not $NoDirectAccess) {
  if ($ts) { Write-Host (" Direct IP (Tailscale): {0}" -f $ts) }
  else     { Write-Host  " Direct IP        : install/login Tailscale to use the backup channel" }
}
Write-Host " Phone            : RustDesk app -> log in an account -> enter Device ID + password"
Write-Host "========================================================" -ForegroundColor Green
