<#
  Tune-Smooth.ps1 - find what makes Windows feel slow and make it feel smooth, Mac-style.
  Usage:
    .\Tune-Smooth.ps1             # report only (safe)
    .\Tune-Smooth.ps1 -Apply      # turn on animations + transparency, Best performance power mode (no admin)
    .\Tune-Smooth.ps1 -Install QuickLook,PowerToys,TranslucentTB,Lively   # Mac-style apps via winget
#>
param([switch]$Apply, [ValidateSet('QuickLook','PowerToys','TranslucentTB','Lively')][string[]]$Install)

$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$per = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$wm  = 'HKCU:\Control Panel\Desktop\WindowMetrics'
$pwr = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes'
$best = 'ded574b5-45a0-4f42-8737-46345c09c238'
$modes = @{ $best='Best performance'; '961cc777-2547-4f9d-8174-7d86181b8a7a'='Best power efficiency';
            '00000000-0000-0000-0000-000000000000'='Balanced' }
Add-Type -Namespace W -Name U -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, ref bool c, uint d);
[DllImport("user32.dll", EntryPoint="SystemParametersInfo")] public static extern bool SpiSet(uint a, uint b, IntPtr c, uint d);
'@
function Get-Reg($p, $n) { (Get-ItemProperty $p -EA SilentlyContinue).$n }
function Show($ok, $text, $hint) { "  [{0}] {1}{2}" -f $(if ($ok) { 'ok' } else { '!!' }), $text, $(if (!$ok -and $hint) { "  -> $hint" }) }

if ($Apply) {
  "`nApplying smooth settings..."
  [void][W.U]::SpiSet(0x1043, 0, [IntPtr]1, 3)          # SPI_SETCLIENTAREAANIMATION: master "Animation effects" switch
  Set-ItemProperty $per EnableTransparency 1 -Type DWord
  Set-ItemProperty $adv TaskbarAnimations 1 -Type DWord
  Set-ItemProperty $wm  MinAnimate '1'                  # minimize/maximize animation
  powercfg /overlaysetactive $best                      # Settings > Power > Best performance (current power source)
  "  done - sign out and back in once so every app picks it up"
}

if ($Install) {
  $ids = @{ QuickLook='QL-Win.QuickLook'; PowerToys='Microsoft.PowerToys'; Lively='rocksdanister.LivelyWallpaper'
            TranslucentTB='9PF4KZ2VN4W9' }  # TranslucentTB from msstore: its winget-source download timed out (0x80072ee2)
  foreach ($a in $Install) {
    "`nInstalling $a..."
    $src = if ($a -eq 'TranslucentTB') { 'msstore' } else { 'winget' }
    winget install --id $ids[$a] -e --source $src --accept-package-agreements --accept-source-agreements
  }
  # QuickLook and PowerToys don't always add themselves to startup - make sure they survive a reboot
  $sh = New-Object -ComObject WScript.Shell
  foreach ($e in "$env:LOCALAPPDATA\Programs\QuickLook\QuickLook.exe", "$env:LOCALAPPDATA\PowerToys\PowerToys.exe",
                 "$env:ProgramFiles\PowerToys\PowerToys.exe") {
    $n = [IO.Path]::GetFileNameWithoutExtension($e)
    if ($Install -contains $n -and (Test-Path $e)) {
      $l = $sh.CreateShortcut("$([Environment]::GetFolderPath('Startup'))\$n.lnk"); $l.TargetPath = $e; $l.Save()
      Start-Process $e; "  $n added to startup and started"
    }
  }
  "  TranslucentTB / Lively: open them once from Start - they set their own startup"
}

# ---------------- Report ----------------
$os  = Get-CimInstance Win32_OperatingSystem
$gpu = Get-CimInstance Win32_VideoController | Where-Object CurrentRefreshRate | Select-Object -First 1
"`n== Smoothness report | $($gpu.Name) | $($gpu.CurrentHorizontalResolution)x$($gpu.CurrentVerticalResolution) @ $($gpu.CurrentRefreshRate) Hz =="

"`n[1] Display"
# ponytail: MaxRefreshRate is driver-reported and sometimes wrong; Settings > Display > Advanced display lists real rates
$hz = $gpu.CurrentRefreshRate
Show ($hz -ge $gpu.MaxRefreshRate -or !$gpu.MaxRefreshRate) "refresh $hz Hz (max reported $($gpu.MaxRefreshRate) Hz)" 'Settings > Display > Advanced display > pick the highest rate'
if ($hz -le 60) { "  note: 60 Hz panel - animations can be smooth, but not 120 Hz ProMotion smooth. That's hardware." }
Show ($gpu.Name -notmatch 'Basic') "GPU driver: $($gpu.Name)" 'missing GPU driver - run Check-Drivers.ps1 -Fix'

"`n[2] Animations and look"
$anim = $false; [void][W.U]::SystemParametersInfo(0x1042, 0, [ref]$anim, 0)
Show $anim 'Animation effects' 'run -Apply'
Show ((Get-Reg $per EnableTransparency) -eq 1) 'Transparency (acrylic/blur)' 'run -Apply'
Show ((Get-Reg $adv TaskbarAnimations) -ne 0) 'Taskbar animations' 'run -Apply'
Show ((Get-Reg $wm MinAnimate) -ne '0') 'Minimize/maximize animation' 'run -Apply'

"`n[3] Power"
$ov = Get-Reg $pwr ActiveOverlayAcPowerScheme
$name = if ($modes[$ov]) { $modes[$ov] } else { 'Balanced' }
Show ($ov -eq $best) "Power mode on charger: $name" 'run -Apply (or Settings > System > Power > Best performance)'

"`n[4] Resources"
$free = [math]::Round($os.FreePhysicalMemory / 1MB, 1); $tot = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
Show ($free / $tot -gt 0.2) "RAM free $free / $tot GB" 'close heavy apps below or add RAM'
$c = Get-PSDrive C
Show ($c.Free / ($c.Used + $c.Free) -gt 0.1) ("C: free {0:N0} GB" -f ($c.Free / 1GB)) 'free up space (Settings > System > Storage > Cleanup recommendations)'
"  Top memory users:"
Get-Process | Group-Object Name | ForEach-Object { [pscustomobject]@{ N = $_.Name; MB = ($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB } } |
  Sort-Object MB -Descending | Select-Object -First 6 | ForEach-Object { "    {0,6:N0} MB  {1}" -f $_.MB, $_.N }

"`n[5] Startup apps (each one slows boot a bit)"
$off = foreach ($h in 'HKCU', 'HKLM') { foreach ($k in 'Run', 'Run32', 'StartupFolder') {
  $p = Get-Item "${h}:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\$k" -EA SilentlyContinue
  if ($p) { $p.Property | Where-Object { $p.GetValue($_)[0] % 2 } } } }   # odd first byte = disabled in Task Manager
$on = Get-CimInstance Win32_StartupCommand | Where-Object { $off -notcontains $_.Name -and $off -notcontains "$($_.Name).lnk" } |
  Sort-Object Name -Unique
"  $(@($on).Count) enabled: $(($on.Name) -join ', ')"
"  -> disable ones you don't need: Task Manager > Startup apps"

"`n[6] Mac-style apps"
$apps = Get-StartApps
foreach ($a in @{ QuickLook='Space bar previews files (like Finder)'; PowerToys='Alt+Space search (like Spotlight), FancyZones';
                  TranslucentTB='see-through taskbar (like the Dock)'; Lively='animated wallpapers' }.GetEnumerator()) {
  Show ($apps.Name -match $a.Key) "$($a.Key) - $($a.Value)" "-Install $($a.Key)"
}

"`nTouchpad gestures (built in): 3 fingers up = all windows, down = desktop, 4 fingers left/right = switch desktops"
