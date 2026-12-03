<p align="center">
  <img src="assets/banner.png" alt="RustDesk 一键部署" width="100%">
</p>

<p align="center">
  <b>把这个仓库链接丢给你的 AI，它就能在你的 Windows 上装好 RustDesk 远程桌面。</b><br>
  免费 · 无订阅 · 手机随时连回家里电脑 · 自带 Tailscale 备用通道 · 防火墙自动收紧
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0078D6?logo=windows&logoColor=white" alt="Windows">
  <img src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?logo=powershell&logoColor=white" alt="PowerShell">
  <img src="https://img.shields.io/badge/RustDesk-latest-F2994A" alt="RustDesk">
  <img src="https://img.shields.io/badge/AI--Agent-ready-5EEAD4" alt="AI Agent ready">
  <img src="https://img.shields.io/badge/license-MIT-22C55E" alt="MIT">
</p>

---

## 为什么做这个

常用的远程软件把「异地控制」改成了付费会员。RustDesk 是开源免费的替代品，但真装起来有几个坑：安装器装完不退出、官方公共服务器突然要求先登录、默认防火墙对公网 IPv6 全开。

这个仓库把一次真实部署踩过的坑整理成 **一个脚本 + 一份给 AI 看的说明书**，任何能执行 PowerShell 的 AI Agent 都能照着一次装好。

## 🤖 用 AI 一键部署（推荐）

<p align="center"><img src="assets/steps.png" alt="三步完成" width="100%"></p>

把下面这句话连同仓库链接发给你的 AI（Claude Code、Cursor、Codex、OpenClaw 等能在电脑上执行命令的 Agent）：

```text
按这个仓库的 AGENTS.md，在这台 Windows 电脑上部署 RustDesk：
https://github.com/Oldleeo/rustdesk-oneclick
```

AI 会问你要一个新密码，装好后回报 **设备 ID**。说明书在 [`AGENTS.md`](AGENTS.md)，里面写清了每一步怎么做、怎么验证、出错怎么查。

> 网页版聊天 AI（只能聊天、不能在你电脑上执行命令）做不了这件事，那就用下面的手动方式。

## ⚡ 手动一行命令

以 **管理员身份** 打开 PowerShell，粘贴：

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Oldleeo/rustdesk-oneclick/main/scripts/install.ps1)))
```

脚本会让你输入一个永久密码（输入时不显示），然后自动完成：

| 步骤 | 做了什么 |
|---|---|
| 1. 下载 | 从 RustDesk 官方 GitHub Releases 拿最新 x86_64 安装包，校验文件大小 |
| 2. 安装 | 静默安装；不等安装器退出，改为检查服务是否运行（安装器本来就不会自己退出） |
| 3. 密码 | 设置永久密码，手机连接时不用电脑端点「接受」 |
| 4. 直连 | 打开「直连 IP 访问」，端口 21118 |
| 5. 防火墙 | 入站只放行 局域网 + Tailscale 网段（`100.64.0.0/10`），公网不可达 |
| 6. 汇报 | 打印设备 ID、服务状态、Tailscale IP |

可选参数：`-NoDirectAccess` 不开直连，`-NoFirewallRestrict` 不收紧防火墙（不推荐），`-DirectPort 21118` 改端口。

## 🧭 原理：两条通道互为备份

<p align="center"><img src="assets/architecture.png" alt="两条通道" width="100%"></p>

- **主通道**：手机 RustDesk App 输入 **设备 ID + 密码**，经官方公共服务器打洞/中继。会话本身端到端加密。
- **备用通道**：手机和电脑都开 **Tailscale**，在 ID 框里直接填电脑的 `100.x.x.x` 地址。不经过任何 RustDesk 服务器、不需要 RustDesk 账号、不需要公网端口映射。

## 📱 手机怎么连

1. 装 RustDesk App（iOS / Android）。
2. **先在 App 里登录 RustDesk 账号**（Google / GitHub 都行）。官方公共服务器现在会拒绝未登录的连接，报错是：
   `The connection is not allowed ... this public server currently requires users to log in before connecting.`
   这不是网络问题，改配置、换端口都没用。
3. 输入设备 ID 和密码，连上。

## 🩺 常见问题

| 现象 | 原因 | 怎么办 |
|---|---|---|
| 提示 `requires users to log in` | 官方服务器反滥用策略 | 手机 App 登录账号，或走 Tailscale 直连 |
| ID 不存在 / 一直转圈 | 电脑没注册上 | 电脑上跑 `RustDesk.exe --get-id` 核对 |
| 连上黑屏 | 电脑锁屏或没人登录 | 先在电脑本地登录 |
| 直连 IP 连不上 | 手机没开 Tailscale 或不在同一账号 | 两边都开 Tailscale，ping 一下 100.x 地址 |
| 安装卡住不动 | 安装器已知行为 | 不用管，脚本按服务状态判断 |

## ↩️ 回滚 / 卸载

```powershell
.\scripts\uninstall.ps1          # 恢复配置和防火墙默认值
.\scripts\uninstall.ps1 -Remove  # 同时彻底卸载 RustDesk
```

## 📂 仓库结构

```text
rustdesk-oneclick/
├── AGENTS.md            给 AI Agent 的部署说明书
├── scripts/
│   ├── install.ps1      一键部署脚本
│   └── uninstall.ps1    回滚 / 卸载
├── docs/部署记录.md      一次真实部署的完整记录（已脱敏）
└── assets/              配图
```

## 🔐 安全提醒

- 密码不要发在公开场合；如果在聊天里给过 AI，装好后自己换一个：`RustDesk.exe --password "新密码"`。
- 想完全不依赖官方服务器，可以在自己的 VPS 上自建 `hbbs` / `hbbr`（开放 21115–21119 TCP/UDP）。
- 本仓库只是官方 RustDesk 的部署脚本，不修改、不分发 RustDesk 本身。

---

<p align="center">MIT License · 作者 老李 Oldlee</p>
