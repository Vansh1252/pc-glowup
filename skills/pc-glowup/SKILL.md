---
name: pc-glowup
description: Make a Windows laptop fast and smooth like a Mac. Checks for broken or outdated drivers, failed BIOS/firmware updates and restarts that never finish, then fixes them (HP, Dell, any brand). Also turns on smooth animations, transparency and Best performance mode, finds what slows the PC down, and can install Mac-style apps (QuickLook, PowerToys, TranslucentTB, Lively). Use when the user says the PC is slow, laggy or not smooth, drivers aren't set up right, updates or restarts won't finish, or they want Windows to feel like macOS.
---

# pc-glowup

Two PowerShell scripts live in `scripts/` inside this skill's folder. `<skill-dir>` below means that folder's full path. Run them with your shell tool. On Windows, run them through PowerShell: `powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\X.ps1"`.

Always report first, explain the result in plain words, then fix only what the user agrees to.

## Part 1: Fix what's broken (`Check-Drivers.ps1`)

Report (safe, no admin):

```powershell
powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Check-Drivers.ps1"
```

- **[1] Problem devices.** Code 14 means restart. Code 28/31/39 means the driver is missing or broken. "degraded" with no code usually means a leftover driver from uninstalled software (Intel XTU is a common one).
- **[2] Old vendor drivers.** Information only. They're often already the OEM's latest. Only `-Fix` can tell.
- **[3] Generic drivers** (Microsoft Basic Display etc.) on real hardware mean the real driver is missing.
- **[4] Firmware capsules.** FAILED means Windows staged a BIOS/firmware update and it didn't apply at boot.
- **[5] Pending restart.** Lists what's waiting, and warns if Fast Startup is on.

Fix (needs admin). You can't elevate, so tell the user to open **Terminal (Admin)** and paste:

```powershell
powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Check-Drivers.ps1" -Fix
```

It picks the update tool by brand: HP uses HP Image Assistant, Dell uses Dell Command Update, and anything else uses Windows Update drivers. It installs the tool with winget if needed, waits for it to finish (5–20 minutes), and prints what the exit code means. Ask the user to paste the output back. Reports go to `scripts\report\`. Afterwards: restart on the charger, then run the report again.

| Symptom | Cause | Fix |
|---|---|---|
| "Restart required" never goes away | **Shut down** with Fast Startup on is really hibernate | Use Start > **Restart**. Optional (admin): `powercfg /h off` |
| Firmware FAILED, BIOS unchanged after restart | UEFI capsule refused (low battery, no charger, 0xC000009A) | Charger in, battery >50%, restart once. If it still fails, `-Fix` flashes the BIOS with the vendor's own updater |
| Degraded device, no code | Orphan driver from uninstalled software | The report shows the INF. As admin: `pnputil /delete-driver oemNN.inf /uninstall /force`. **Ask first** |
| Windows Update stuck | Corrupt update cache | As admin: `net stop wuauserv; net stop bits; Rename-Item C:\Windows\SoftwareDistribution SoftwareDistribution.old; net start bits; net start wuauserv`. **Ask first** |
| HPIA 3020 / DCU error | One package needed a restart first | Restart, run `-Fix` again |

## Part 2: Make it smooth (`Tune-Smooth.ps1`)

Report (safe):

```powershell
powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Tune-Smooth.ps1"
```

It shows `[ok]` / `[!!]` for display refresh rate, GPU driver, animations, transparency, power mode, RAM, disk, top memory users, startup apps and Mac-style apps.

- `-Apply` (no admin): turns on animation effects, transparency, taskbar and minimize animations, and Best performance power mode. The user should sign out and back in once afterwards.
- `-Install <names>`: ask the user which apps they want first, and offer each with what it does:
  - **QuickLook**: press Space to preview a file, like Finder
  - **PowerToys**: Alt+Space search like Spotlight, plus FancyZones window layouts
  - **TranslucentTB**: see-through taskbar, like the Dock
  - **Lively**: animated wallpapers (set it to pause on battery)

  Example: `-Install QuickLook,PowerToys`. Installs use winget.
- Startup apps: suggest disabling ones the user doesn't need in Task Manager > Startup apps. Never disable them yourself.

Be honest about the display. A 60 Hz screen can feel smooth, but never like a 120 Hz MacBook. If the panel supports a higher rate than the one in use, tell the user where to set it (Settings > Display > Advanced display).

## Rules

- Report first. Never delete drivers, rename system folders or install apps without the user saying yes.
- BIOS updates need the charger plugged in. Never let the laptop lose power mid-flash.
- If `-Fix` says "nothing to update" but old drivers remain, they're the OEM's latest. Say so and stop.
