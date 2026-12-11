# pc-glowup

Make your Windows laptop fast and smooth, like a Mac.

An AI agent skill for **Claude Code** and **OpenAI Codex** (and any agent that reads `SKILL.md`). Say "my laptop is slow" or "make it smooth like a Mac", and the agent checks what's wrong and fixes it.

## What it does

**1. Fixes what's broken**
- Finds devices with errors, missing drivers, and old or generic drivers.
- Catches BIOS/firmware updates that failed, and restarts that never finish. Fast Startup is a common cause: "Shut down" is really hibernate, so pending updates never finish.
- Installs the right drivers and BIOS for your laptop:
  - **HP:** HP Image Assistant (tested on an EliteBook 830 G7)
  - **Dell:** Dell Command Update (not tested yet)
  - **Lenovo and other brands:** Windows Update drivers (not tested yet)

**2. Makes it smooth**
- Turns on animations, transparency/blur and Best performance power mode.
- Shows which apps use the most memory and which run at startup.
- Checks your display refresh rate and GPU driver.
- Can install Mac-style apps on request:

| App | Feels like |
|---|---|
| QuickLook | Press Space to preview files, like Finder |
| PowerToys | Alt+Space search, like Spotlight |
| TranslucentTB | See-through taskbar, like the Dock |
| Lively Wallpaper | Animated wallpapers |

A 60 Hz screen can feel smooth, but not like a 120 Hz MacBook. The skill tells you which you have.

**3. Finds hidden things you don't know about** (report only, changes nothing)
- Apps that can see your screen or track you: remote-access tools (AnyDesk, TeamViewer, UltraViewer…) and monitoring tools (TimeChamp, Hubstaff, ActivTrak…).
- Programs that start by themselves but don't appear in Task Manager's Startup tab: scheduled tasks and services. Unsigned or missing files are flagged.
- Background apps with no window that are using your memory.
- Leftover drivers from software you uninstalled.
- Hidden space users: temp files, update caches, Windows.old, the hibernation file, WSL/Docker disks.
- Security: Defender status, past threats, hosts-file redirects, hidden proxy.

## Install

### Claude Code

```
/plugin marketplace add Vansh1252/pc-glowup
/plugin install pc-glowup@pc-glowup
```

Or copy the skill by hand:

```powershell
git clone https://github.com/Vansh1252/pc-glowup $env:TEMP\pc-glowup
Copy-Item $env:TEMP\pc-glowup\skills\pc-glowup $HOME\.claude\skills\ -Recurse
```

### OpenAI Codex

```powershell
git clone https://github.com/Vansh1252/pc-glowup $env:TEMP\pc-glowup
Copy-Item $env:TEMP\pc-glowup\skills\pc-glowup $HOME\.agents\skills\ -Recurse   # older Codex versions: $HOME\.codex\skills\
```

Restart Codex, then type `$pc-glowup` or ask "make my laptop smooth".

## Use

- Claude Code: `/pc-glowup`, or just say "my laptop is slow" or "check my drivers".
- Codex: `$pc-glowup`, or the same plain request.

To run the scripts without an agent:

```powershell
cd skills\pc-glowup\scripts
.\Check-Drivers.ps1          # driver/BIOS/restart report (safe)
.\Check-Drivers.ps1 -Fix     # admin terminal: install driver + BIOS updates
.\Tune-Smooth.ps1            # smoothness report (safe)
.\Tune-Smooth.ps1 -Apply     # turn on animations, transparency, Best performance
.\Tune-Smooth.ps1 -Install QuickLook,PowerToys,TranslucentTB,Lively
.\Find-Hidden.ps1            # hidden apps, autostarts, leftovers, space, security (report only)
```

Keep the laptop on the charger during BIOS updates.

## Repo layout

```
.claude-plugin/
  plugin.json            # Claude Code plugin info
  marketplace.json       # lets people install it with /plugin
skills/pc-glowup/        # the skill (same folder works in Claude Code and Codex)
  SKILL.md
  scripts/
    Check-Drivers.ps1    # drivers, BIOS, restarts
    Tune-Smooth.ps1      # animations, power, apps
    Find-Hidden.ps1      # hidden things report
```

## License

MIT
