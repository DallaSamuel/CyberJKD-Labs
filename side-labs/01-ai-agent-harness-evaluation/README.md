# AI Agent Harness Evaluation: Testing a Viral "Best AI Setup" From a Security Lens

![Status](https://img.shields.io/badge/Status-Complete-success?style=flat-square)
![Platform](https://img.shields.io/badge/Platform-Windows%2011%20%2B%20WSL2-0078D6?style=flat-square&logo=windows)
![Ubuntu](https://img.shields.io/badge/Ubuntu-24.04-E95420?style=flat-square&logo=ubuntu&logoColor=white)
![Claude Code](https://img.shields.io/badge/Claude%20Code-2.1.334-D97757?style=flat-square)
![Bun](https://img.shields.io/badge/Bun-1.4.5-000000?style=flat-square&logo=bun)
![Focus](https://img.shields.io/badge/Focus-Supply%20Chain%20Review-critical?style=flat-square)

| | |
|---|---|
| **Author** | Dalla Samuel (CyberJKD) |
| **Date** | December 1 to 2, 2026 |
| **Platform** | HP EliteBook 835 G8, Windows 11, WSL2 Ubuntu 24.04 |
| **Lab Source** | NetworkChuck, "Best AI setup" short (sponsored by Hostinger): [youtube.com/watch?v=oeDmO6Z-yns](https://www.youtube.com/watch?v=oeDmO6Z-yns) |
| **Roadmap** | Side lab: AI-assisted security workflow tooling |

---

## Objective

A popular 60-second video claims five steps give you "the absolute best AI setup":

1. Run Claude Code or Codex in the terminal instead of a GUI
2. Install LifeOS for memory, skills and an "Algorithm"
3. Use Herdr to run several agent panes with notifications
4. Run all of it on a Hostinger VPS
5. Rely on VPS snapshots and backups

I followed the steps on my own laptop to find out what each one actually installs, what data it sends, what it costs, and whether it fits how I work as a cloud security student. I treated every install script as untrusted until I had read what it does.

## Business Problem

Agent tooling is spreading fast through short-form video, usually with one-line installers (`curl ... | bash`) and sponsored hosting offers. A security-minded user needs to answer three questions before adopting any of it:

- **Supply chain:** What does this script download and execute, and can I verify it?
- **Data flow:** What leaves my machine, how often, and to whom?
- **Cost and fit:** Is the recurring cost justified by a workload I actually have?

## Environment

| Component | Detail |
|---|---|
| Host | HP EliteBook 835 G8, AMD Ryzen 3 PRO 5450U, 32 GB RAM |
| Host OS | Windows 11, Windows Terminal, PowerShell 5.1 |
| Linux layer | WSL2, Ubuntu 24.04 (default user: `root`) |
| AI subscription | Claude Pro |
| Harness | Claude Code 2.1.334 (WSL native install and Windows native install) |
| Runtime | bun 1.4.5, Node.js 24.12.0, git |
| Extra tools | ripgrep, jq, unzip |
| Framework tested | LifeOS 8.761.0 (Daniel Miessler) |

## Key Concepts

- **Agent harness:** the program that wraps a model and gives it tools (shell, files, web). Claude Code is the harness here.
- **Pipe-to-shell install:** `curl -fsSL <url> | bash` runs remote code immediately with your user's permissions. It is convenient and a classic supply chain risk.
- **Integrity vs authenticity:** a SHA-256 hash proves a file was not corrupted in transit; only a signature proves who published it.
- **Least privilege:** agent tools that can run commands should run as a normal user, not `root`.
- **Background services:** `systemd --user` units keep running after you close the terminal, so they need the same scrutiny as the installer.

## Architecture

![Architecture](screenshots/architecture.png)

```
Windows 11 host (KEPT)
├── Windows Terminal / PowerShell 5.1
└── Claude Code 2.1.334 (native)  C:\Users\dalla\.local\bin\claude.exe

WSL2: Ubuntu 24.04 (LifeOS installed, evaluated, then removed)
├── Claude Code 2.1.334           ~/.local/bin/claude
├── bun 1.4.5 / Node 24 / git / ripgrep / jq
├── ~/.claude                     git repo, rollback commit 2af1f90
│   ├── skills/LifeOS             installer payload
│   └── LIFEOS/                   core, tools, system prompt
├── ~/.config/LIFEOS              personal files (identity, TELOS)
└── systemd --user
    └── Pulse dashboard           127.0.0.1:31337 (local only)

Not adopted
├── Herdr multiplexer             not installed
└── Hostinger KVM 2 VPS           not purchased
```

---

## Walkthrough

### Step 1: Terminal harness (done)

I checked WSL first and found Ubuntu 24.04 on WSL2 already installed, so no reboot was needed.

```bash
wsl -l -v
for t in git node npm bun claude; do printf '%-7s ' $t; command -v $t || echo MISSING; done
```

Result: git, Node 24 and Claude Code were present. bun was missing.

**Problem found:** the existing Claude Code was v2.0.76. Its default model had been retired, so every prompt failed:

```
API Error: 404 {"type":"not_found_error","message":"model: claude-sonnet-4-5-20250929"}
```

**Fix:** update to the current release, then switch to the native installer.

```bash
npm install -g @anthropic-ai/claude-code@latest   # 2.1.334
curl -fsSL https://claude.ai/install.sh | bash    # native install, replaces the npm copy
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc && source ~/.bashrc
```

The native installer removed the npm binary but put the new one in `~/.local/bin`, which was not on `PATH`. The PATH line fixed `claude: command not found`.

### Step 5 before Step 2: backup first

I did the video's last step before anything else, because I wanted a rollback point before a third party script touched my agent config. No VPS needed; git is enough:

```bash
mkdir -p ~/.claude && cd ~/.claude && git init -q && git add -A \
  && git -c user.name="Dalla Samuel" -c user.email="dallasamuel233@gmail.com" \
     commit -qm "Backup before LifeOS"
# -> 2af1f90 Backup before LifeOS
```

This repo contains the Claude login token (`.credentials.json`), so it stays local and is never pushed.

### Step 2: LifeOS (installed, then reviewed)

**Installer review before running.** I read `https://ourlifeos.ai/install.sh` before executing it. Findings:

| Check | Result |
|---|---|
| sudo | None |
| Services installed by the script | None (services come later, in the guided setup) |
| Downloads | GitHub release tarball, resolved to a commit SHA |
| Writes | `~/.claude/skills/LifeOS`, appends to `~/.claude/.gitignore` |
| Shell rc changes | Only replaces stale aliases, backs up the rc file first |
| Existing files | Old skill folder is backed up, not deleted |
| Integrity | SHA-256 printed, only enforced if you set `LIFEOS_EXPECTED_SHA256` |
| Authenticity | No signature published for the archive |
| Dry run | Supported with `DRY_RUN=1` |

Verdict: reasonably written and transparent, but **unsigned**. Trust rests entirely on the GitHub account.

The installer stopped at the prerequisite check because bun was missing, so I installed it and re-ran:

```bash
curl -fsSL https://bun.sh/install | bash
source ~/.bashrc && bun --version   # 1.4.5
curl -fsSL https://ourlifeos.ai/install.sh | bash
```

**Guided setup.** LifeOS hands off to Claude Code, where the setup skill runs read-only detection, shows a dry-run plan, and asks for consent. Its disclosure was detailed. Decisions I made:

| Component | What it does | Decision | Reason |
|---|---|---|---|
| Pulse | Dashboard on 127.0.0.1:31337 | Kept | Local only; also required for the SkillGuard and AgentGuard checks |
| Conduit | Records the app in focus every 2 minutes | Declined | Activity tracking I do not need |
| Conduit insight | Sends an hourly activity summary to the model | Declined | Recurring model calls on my Pro limit |
| Deriver | Daily summary of learning notes | Kept, but it does not run on Linux | |
| Model sync | Daily download of the model and price list | Kept, but it crashed on install | Left a stray macOS `.plist` file |
| Statusline weather | Sends IP to ipinfo.io, location to open-meteo.com | Off | IP leak, and wrong anyway behind a VPN |
| Helm, Nerd Font | Terminal theming | Skipped | No kitty on WSL |
| LifeOS auto mode | Pre-approves more commands | Off | Wanted to see each action on a new system |
| Optional tools | ripgrep, jq | Installed | Local only, no recurring cost |

Interview: set my name (CyberJKD) and assistant name (Sifu), voice off, first project registered.

![LifeOS interview and statusline](screenshots/lifeos-interview-statusline.png)

### Step 3: Herdr (not installed)

Herdr is a terminal multiplexer for running several agents side by side. It needs a Unix terminal. Once I decided to run Claude natively on Windows, it no longer fit, so I skipped it.

### Step 4: VPS (not purchased)

I checked the "Black Friday" offer against independent price tracking before considering it:

| Item | Value |
|---|---|
| Plan | Hostinger KVM 2 (2 vCPU, 8 GB RAM, 100 GB NVMe) |
| Sale price | $8.79/mo on a 24-month term |
| Upfront | $210.96 |
| Renewal | $14.99/mo |
| Sale window | October 19 to December 14, 2026 |
| Observation | The sale price matched the August price; "67% off" is measured against a $19.49 list price |

The urgency in the video ("right now is the absolute best time") is a sponsorship script. I have no always-on workload that needs a server yet, so the cost is not justified today.

### Final decision: native Windows

I did not want a Linux layer between me and my Windows files for daily work, so I installed Claude Code natively:

```powershell
irm https://claude.ai/install.ps1 | iex
[Environment]::SetEnvironmentVariable("Path",
  [Environment]::GetEnvironmentVariable("Path","User") + ";$env:USERPROFILE\.local\bin", "User")
claude
```

![Claude Code running natively on Windows](screenshots/claude-code-native-windows.png)

---

## Command Reference

| Task | Command |
|---|---|
| List WSL distros | `wsl -l -v` |
| Enter Ubuntu | `wsl` |
| Check for a tool | `command -v <tool>` |
| Update Claude Code (npm) | `npm install -g @anthropic-ai/claude-code@latest` |
| Native install (Linux) | `curl -fsSL https://claude.ai/install.sh \| bash` |
| Native install (Windows) | `irm https://claude.ai/install.ps1 \| iex` |
| Check version | `claude --version` |
| Switch model | `/model` inside Claude Code |
| Cycle permission mode | `Shift+Tab` inside Claude Code |
| LifeOS dry run | `DRY_RUN=1 bash install.sh` |
| LifeOS health check | `lifeos doctor` |
| Roll back agent config | `cd ~/.claude && git reset --hard 2af1f90` |

## Verification Checklist

- [x] WSL2 and Ubuntu 24.04 confirmed present
- [x] Rollback commit created before any third party install (`2af1f90`)
- [x] LifeOS installer read and reviewed before execution
- [x] Background services and network endpoints reviewed before consenting
- [x] Activity tracking (Conduit) and IP-leaking weather declined
- [x] LifeOS setup completed and Pulse dashboard reachable locally
- [x] Claude Code updated from v2.0.76 to v2.1.334
- [x] Native Windows Claude Code installed, on PATH, signed in
- [x] LifeOS removed from WSL: systemd units disabled and deleted, `~/.claude` restored to `2af1f90`, `~/.config/LIFEOS` and the `lifeos` alias removed

### Teardown commands

```bash
# stop and remove LifeOS background services
for u in $(ls ~/.config/systemd/user | grep -i lifeos); do systemctl --user disable --now "$u"; done
rm -rf ~/.config/systemd/user/com.lifeos.*; systemctl --user daemon-reload

# restore agent config to the pre-install backup
mv ~/.claude ~/.claude-lifeos-old && git clone -q ~/.claude-lifeos-old ~/.claude
git -C ~/.claude remote remove origin

# remove personal files, stray macOS plist and the launch alias
rm -rf ~/.config/LIFEOS ~/Library ~/.claude-lifeos-old
sed -i.bak '/alias lifeos=/d' ~/.bashrc
```

Teardown found 5 LifeOS units: `pulse.service`, `worksweep.service` + `.timer`, `derivedsync.path` + `.service`. Two of them (worksweep, derivedsync) were timer or path triggered, so they would have kept running after the terminal closed.

## Review Notes (December 2026)

Things I got wrong or that surprised me, recorded as they happened:

1. **Ran both update commands.** The npm update had already worked; running the native installer as well removed the npm binary and caused `command not found` until PATH was fixed. Lesson: check the result before running the fallback.
2. **Misread the usage bar.** The LifeOS statusline shows the percentage of the limit **remaining**, not used. I briefly thought the install had used 80% of my weekly limit. The Claude usage page confirmed only about 20% was used.
3. **Running as root.** WSL defaulted to `root`. LifeOS itself warned that any pre-approved command could then change any file in the distro. Acceptable for a throwaway test, not for daily use.
4. **Install-by-prompt.** LifeOS is installed by the AI reading instructions and running commands. That is convenient, but it means the agent itself is the installer, so permission mode matters during setup.
5. **Platform gaps.** Several LifeOS parts are macOS-first: the menu bar app, Deriver and Model sync did not run on Linux.

## What I'd Change for Production

- Create a non-root WSL user before installing any agent tooling.
- Pin installs to a known commit and set `LIFEOS_EXPECTED_SHA256` so integrity is enforced, not just printed.
- Run third party agent frameworks in a disposable VM or container first, then promote.
- Keep the `~/.claude` backup repo private and add `.credentials.json` to `.gitignore` explicitly.
- Only move to a VPS once there is an always-on workload (scheduled jobs, remote access), and use the provider's snapshots alongside git.

## Connection to Roadmap

This lab sits next to the roadmap rather than inside a phase. It practices skills a SOC or cloud security role uses every day: reading a script before running it, mapping what a tool sends off the machine, judging vendor marketing against independent data, and keeping a rollback path. The AI harness I kept (Claude Code on Windows) is now part of how I build and document the rest of the CyberJKD labs.

---

*CyberJKD - Becoming dangerous through fundamentals.*
