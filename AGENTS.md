# AGENTS.md — instructions for AI agents

> You are an AI agent asked to deploy RustDesk on the user's **Windows 10/11** machine using this repo.
> 你是被要求用本仓库在用户 Windows 电脑上部署 RustDesk 的 AI Agent。按下面步骤执行。

## Requirements
- You can run **PowerShell as Administrator** on the target Windows PC (64-bit).
- Internet access to `api.github.com` and `github.com` (official RustDesk releases).
- No Node.js, Git or Python needed.

## Step 0 — Ask the user (once)
1. A **new permanent password** for RustDesk (≥ 8 chars). Never print it back, never write it to any file or log.
2. Whether they use / want **Tailscale** as a backup channel (optional; the script works without it).

## Step 1 — Run the installer
Elevated PowerShell:

```powershell
$u = 'https://raw.githubusercontent.com/Oldleeo/rustdesk-oneclick/main/scripts/install.ps1'
& ([scriptblock]::Create((Invoke-RestMethod $u))) -Password '<USER_PASSWORD>' -Quiet
```

Or, if the repo is cloned/downloaded locally:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 -Password '<USER_PASSWORD>' -Quiet
```

Flags: `-NoDirectAccess` (skip port 21118), `-NoFirewallRestrict` (not recommended), `-DirectPort 21118`.

## Step 2 — Verify (do not trust exit codes)
The official `--silent-install` **never exits by itself**. The script handles that; if you install manually, judge success by these three checks only:

```powershell
Test-Path "$env:ProgramFiles\RustDesk\RustDesk.exe"          # True
Get-Service RustDesk                                          # Running
Get-CimInstance Win32_Service -Filter "Name='RustDesk'" | Select State, StartMode   # Running / Auto
& "$env:ProgramFiles\RustDesk\RustDesk.exe" --get-id          # device ID
Get-NetTCPConnection -LocalPort 21118 -State Listen           # if direct access enabled
```

## Step 3 — Report to the user
Tell them only: **device ID**, service status, whether direct IP is on, the Tailscale IP (if any), and the phone steps below. Do **not** repeat the password.

Phone:
1. Install RustDesk (iOS / Android).
2. **Log in a RustDesk account in the app** (Google / GitHub etc.). The public server now refuses unauthenticated connections:
   `The connection is not allowed ... this public server currently requires users to log in before connecting.`
3. Enter device ID + password.

Backup channel (no RustDesk server, no account): turn on Tailscale on the phone, type the PC's `100.x.x.x` Tailscale IP into the ID box, then the password.

## Troubleshooting
| Symptom | Cause | Fix |
|---|---|---|
| `connection is not allowed ... requires users to log in` | Public server anti-abuse policy, not a network issue | Log in on the phone app, or use Tailscale direct IP |
| ID not found / spinning | Host not registered | `--get-id`; check `...\RustDesk\log\server\` for `start rendezvous mediator` |
| Black screen after connect | Host session locked / nobody logged in | Log in locally first |
| Direct IP fails | Phone Tailscale off or different tailnet | Check Tailscale on both, ping the 100.x IP |
| Installer hangs | Known behavior | Ignore, verify with Step 2 |
| Service not auto-starting | StartupType changed | `Set-Service RustDesk -StartupType Automatic` |

## Rollback
```powershell
.\scripts\uninstall.ps1          # restore config + firewall default
.\scripts\uninstall.ps1 -Remove  # also uninstall RustDesk
```

## Safety rules for agents
- Never log, echo or commit the password. If it was typed in a chat, suggest changing it: `RustDesk.exe --password "<new>"`.
- Keep inbound firewall limited to `LocalSubnet` + `100.64.0.0/10` unless the user explicitly asks otherwise — on machines with public IPv6, the default `Any` exposes port 21118 to the internet.
- Do not disable other remote tools without asking the user.
