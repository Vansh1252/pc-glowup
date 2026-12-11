<#
  Check-Drivers.ps1 - driver / BIOS / restart health check for any Windows PC.
  Usage:
    .\Check-Drivers.ps1               # report only (safe, no admin)
    .\Check-Drivers.ps1 -Fix          # (admin) install updates: HP->HPIA, Dell->Dell Command Update, else Windows Update
    .\Check-Drivers.ps1 -OldYears 2   # flag vendor drivers older than N years (default 3)
#>
param([switch]$Fix, [int]$OldYears = 3)

$codes = @{ 1='Not configured / no driver'; 3='Driver corrupt or low memory'; 10='Device cannot start';
  12='Resource conflict'; 14='Restart required'; 18='Reinstall driver'; 19='Registry config corrupt';
  22='Device disabled'; 24='Not present / not working'; 28='Driver not installed'; 31='Driver failed to load';
  39='Driver missing or corrupt'; 43='Device reported a failure'; 45='Not connected'; 52='Driver signature blocked' }

$cs   = Get-CimInstance Win32_ComputerSystem
$bios = Get-CimInstance Win32_BIOS
$up   = (Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
"`n== $($cs.Manufacturer) $($cs.Model) | BIOS $($bios.SMBIOSBIOSVersion) ($($bios.ReleaseDate.ToString('yyyy-MM-dd'))) | up $([int]$up.TotalHours)h =="

"`n[1] Devices with problems"
$bad = @(Get-PnpDevice -PresentOnly | Where-Object Status -ne 'OK' | ForEach-Object {
  $pc = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName DEVPKEY_Device_ProblemCode -EA SilentlyContinue).Data
  $_ | Add-Member -PassThru NoteProperty Code $pc })
if (!$bad) { "  none - all present devices OK" }
foreach ($d in $bad) {
  $why = if ($d.Code) { "code $($d.Code) - $($codes[[int]$d.Code])" } else { 'degraded' }
  "  [{0}] {1}  ({2})  {3}" -f $d.Status, $d.FriendlyName, $why, $d.InstanceId
}

"`n[2] Vendor drivers older than $OldYears years (info only - may already be the OEM's latest; -Fix checks)"
$cut = (Get-Date).AddYears(-$OldYears)
# ponytail: skips 1968-dated INF-only Intel chipset entries; those are normal placeholders, not stale drivers
Get-CimInstance Win32_PnPSignedDriver |
  Where-Object { $_.DriverProviderName -and $_.DriverProviderName -notmatch 'Microsoft' -and
                 $_.DriverDate -and $_.DriverDate -lt $cut -and $_.DriverDate.Year -gt 1970 } |
  Sort-Object DeviceName -Unique |
  ForEach-Object { "  {0}  {1}  v{2}  ({3})" -f $_.DriverDate.ToString('yyyy-MM-dd'), $_.DeviceName, $_.DriverVersion, $_.InfName }

"`n[3] Fallback (generic) drivers on real hardware"
Get-PnpDevice -PresentOnly -Class Display,Media,Net,Camera -EA SilentlyContinue |
  Where-Object FriendlyName -match 'Basic|Generic|Standard' | ForEach-Object { "  $($_.FriendlyName)" }

"`n[4] Firmware/BIOS capsule updates (staged by Windows, applied on restart)"
# LastAttemptStatus: 0 ok, 1 failed, 2/0xC000009A no resources, 3 wrong version, 4 bad image, 5 auth, 6 no AC power, 7 low battery
$fw = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\FirmwareResources' -EA SilentlyContinue | Get-ItemProperty
if (!$fw) { "  no capsule firmware entries" }
foreach ($f in $fw) {
  $ok = $f.LastAttemptStatus -eq 0
  "  {0}  ver {1:X8}  last attempt {2:X8}  status {3}" -f $f.PSChildName, $f.Version, $f.LastAttemptVersion,
    $(if ($ok) { 'OK' } else { "FAILED (0x{0:X})" -f $f.LastAttemptStatus })
}

"`n[5] Pending restart"
$why = @()
if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $why += 'Windows servicing' }
if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $why += 'Windows Update' }
if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -EA SilentlyContinue).PendingFileRenameOperations) { $why += 'file renames' }
if ($bad | Where-Object Code -eq 14) { $why += 'device code 14' }
"  " + $(if ($why) { "YES ($($why -join ', ')) - use Start > Restart (not Shut down), on charger" } else { 'no' })
$fast = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -EA SilentlyContinue).HiberbootEnabled
if ($fast -eq 1) { "  note: Fast Startup is ON - 'Shut down' is hibernate, so it never finishes pending updates" }

if (!$Fix) { "`nReport only. Run with -Fix (as admin) to install updates."; return }

# ---------------- Fix ----------------
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) {
  throw 'Run PowerShell as Administrator for -Fix.' }
$out = "$PSScriptRoot\report"

# shallow search only: a full -Recurse of Program Files took minutes on a real laptop
function Find-Exe($name, [string[]]$roots) {
  $c = Get-Command $name -EA SilentlyContinue
  if ($c) { return $c.Source }
  foreach ($r in $roots + "$env:LOCALAPPDATA\Microsoft\WinGet\Packages", "$env:ProgramFiles\WinGet\Packages") {
    $f = Get-ChildItem $r -Filter $name -Recurse -Depth 3 -EA SilentlyContinue | Select-Object -First 1
    if ($f) { return $f.FullName }
  }
}
function Get-Tool($name, $roots, $wingetId) {
  $exe = Find-Exe $name $roots
  if (!$exe) {
    "Installing $wingetId via winget..."
    winget install --id $wingetId -e --accept-package-agreements --accept-source-agreements | Out-Host
    $exe = Find-Exe $name $roots
    if (!$exe) { throw "$name not found after install. Paste the winget output above to Claude." }
  }
  "Using $exe" | Out-Host
  $exe
}

switch -Regex ($cs.Manufacturer) {
  '^(HP|Hewlett)' {
    $hpia = Get-Tool HPImageAssistant.exe 'C:\SWSetup', "$env:ProgramFiles\HP", "${env:ProgramFiles(x86)}\HP" HP.ImageAssistant
    "`nRunning HP Image Assistant (drivers + BIOS/firmware), silent - 5-20 min. Report -> $out"
    # Start-Process -Wait: HPIA is a GUI exe, so plain '&' returns instantly with no exit code
    $a = '/Operation:Analyze','/Action:Install','/Category:Drivers,BIOS,Firmware','/Selection:All','/Silent',
         "/ReportFolder:`"$out`"","/SoftpaqDownloadFolder:`"$out\softpaqs`""
    $code = (Start-Process $hpia -ArgumentList $a -Wait -PassThru).ExitCode
    $m = @{ 0='Success - all updates installed'; 256='Nothing to update - already up to date';
            3010='Installed - RESTART needed (on charger)'; 3020='Some installs failed - see report' }[$code]
    "Done (exit $code): $(if ($m) { $m } else { 'see report' })  Report: $out\*.html"
  }
  '^Dell' {
    $dcu = Get-Tool dcu-cli.exe "$env:ProgramFiles\Dell", "${env:ProgramFiles(x86)}\Dell" Dell.CommandUpdate
    "`nRunning Dell Command Update (drivers + BIOS/firmware) - 5-20 min. Log -> $out"
    & $dcu /applyUpdates -silent -reboot=disable "-outputLog=$out\dcu.log"
    $m = @{ 0='Success - all updates installed'; 1='Installed - RESTART needed (on charger)';
            5='RESTART needed, then run -Fix again'; 500='Nothing to update - already up to date' }[$LASTEXITCODE]
    "Done (exit $LASTEXITCODE): $(if ($m) { $m } else { 'see log' })"
  }
  default {
    # ponytail: Lenovo/others get Windows Update drivers only (OEMs publish most there); add Lenovo System Update if WU misses BIOS
    "`nNo OEM tool for '$($cs.Manufacturer)' - using Windows Update driver catalog"
    $s = New-Object -ComObject Microsoft.Update.Session
    $r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver'")
    if ($r.Updates.Count -eq 0) { "Done: nothing to update - already up to date"; return }
    foreach ($u in $r.Updates) { "  + $($u.Title)"; if (!$u.EulaAccepted) { $u.AcceptEula() } }
    $dl = $s.CreateUpdateDownloader(); $dl.Updates = $r.Updates; [void]$dl.Download()
    $in = $s.CreateUpdateInstaller();  $in.Updates = $r.Updates; $res = $in.Install()
    "Done (result $($res.ResultCode): 2=ok 3=partial 4=failed)$(if ($res.RebootRequired) { ' - RESTART needed (on charger)' })"
  }
}
