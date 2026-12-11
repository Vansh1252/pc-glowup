---
name: pc-glowup
description: Make a Windows laptop fast and smooth like a Mac. Checks for broken or outdated drivers, failed BIOS/firmware updates and restarts that never finish, then fixes them (HP, Dell, any brand). Also turns on smooth animations, transparency and Best performance mode, finds what slows the PC down, and can install Mac-style apps (QuickLook, PowerToys, TranslucentTB, Lively). Finds hidden things the user doesn't know about: remote-access or monitoring software, hidden startup tasks and services, background apps, leftover drivers, hidden space users, and security problems. Use when the user says the PC is slow, laggy or not smooth, drivers aren't set up right, updates or restarts won't finish, they want Windows to feel like macOS, or they ask what is hidden or running on their PC.
---

# pc-glowup

Three PowerShell scripts live in `scripts/` inside this skill's folder. `<skill-dir>` below means that folder's full path. Run them with your shell tool. On Windows, run them through PowerShell: `powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\X.ps1"`.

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

## Part 3: Find hidden things (`Find-Hidden.ps1`)

Report only; it changes nothing. It takes about a minute. As admin it also shows threat history.

```powershell
powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\Find-Hidden.ps1"
```

- **[1] Screen-access and tracking apps.** Remote access (AnyDesk, TeamViewer, UltraViewer, Parsec…) and employee or parental monitoring (TimeChamp, Hubstaff, ActivTrak…). Ask the user whether they or their employer installed each one. **Never uninstall monitoring software on a work laptop**; it may be the employer's. If the user doesn't recognise one, tell them to uninstall it in Settings > Apps and change their passwords.
- **[2] Hidden autostarts.** Scheduled tasks and auto-start services that Task Manager's Startup tab doesn't show. Entries marked UNSIGNED or FILE MISSING deserve a look. FILE MISSING usually means a leftover from an uninstalled app, so the entry is safe to remove. Only with permission:
  - Delete a task: `Unregister-ScheduledTask -TaskName X`
  - Disable a service: `Set-Service X -StartupType Disabled` (admin)
- **[3] Background apps with no window,** sorted by memory. Tell the user what each one is.
- **[4] Leftover drivers.**
  - "Older copies" are harmless rollback copies.
  - "Not connected" packages are mostly for hardware the user plugs in sometimes, or for other models in the OEM's driver pack (e.g. dozens of webcam variants).
  - Point out leftovers from uninstalled software, like AnyDesk's print driver or Intel XTU.
- **[5] Hidden space users.** Items marked "(safe to clean)" can be cleaned in Settings > System > Storage > Temporary files. Never delete the driver store by hand.
- **[6] Security.** Defender status, past threats, hosts-file redirects and proxy settings. For past threats, send the user to Windows Security > Protection history. For an unexpected proxy or hosts entry, ask whether they or their work set it up.

## Rules

- Report first. Never delete drivers, rename system folders, uninstall apps, remove tasks or services, or install apps without the user saying yes.
- BIOS updates need the charger plugged in. Never let the laptop lose power mid-flash.
- If `-Fix` says "nothing to update" but old drivers remain, they're the OEM's latest. Say so and stop.
