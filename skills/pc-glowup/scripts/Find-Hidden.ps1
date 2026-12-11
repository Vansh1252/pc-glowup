<#
  Find-Hidden.ps1 - find things on your PC you probably don't know about.
  Report only - changes nothing. Run as admin to see a bit more (threat history, other users' files).
    .\Find-Hidden.ps1
#>
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
"`n== Hidden things report$(if (!$isAdmin) { ' (not admin - some items hidden)' }) =="

function Get-Exe($cmd) {   # exe path out of a command line like '"C:\x y\a.exe" --arg'
  $cmd = [Environment]::ExpandEnvironmentVariables("$cmd")
  if ($cmd -match '^\s*"([^"]+)"') { $matches[1] } elseif ($cmd -match '^\s*(.+?\.(exe|com|bat|cmd|ps1|vbs|js))\b') { $matches[1] } else { $cmd }
}
function Get-Signer($path) {
  if (!$path -or !(Test-Path -LiteralPath $path)) { return 'FILE MISSING' }
  $s = Get-AuthenticodeSignature -LiteralPath $path -EA SilentlyContinue
  if ($s.Status -eq 'Valid') { $s.SignerCertificate.Subject -replace '^CN="?([^",]+).*', '$1' } else { "UNSIGNED" }
}

# ---- [1] remote access / monitoring ----
"`n[1] Apps that can see your screen, control your PC or track your activity"
# ponytail: name list, not behaviour detection; add names as new tools show up
$watch = 'AnyDesk|TeamViewer|RustDesk|UltraViewer|Splashtop|LogMeIn|ScreenConnect|ConnectWise|TightVNC|UltraVNC|RealVNC|Parsec|' +
         'Remote Utilities|Ammyy|Supremo|NoMachine|Radmin|Chrome Remote Desktop|TimeChamp|Hubstaff|ActivTrak|Teramind|' +
         'Time ?Doctor|Insightful|Workpuls|DeskTime|Kickidler|Veriato|Spyrix|Refog|mSpy|FlexiSpy|KidLogger|Controlio|' +
         'CurrentWare|EmpMonitor|Monitask|ScreenRec|Qustodio|Net Nanny'
$apps = Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
          'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
          'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA SilentlyContinue | Where-Object DisplayName
$procs = Get-Process
$found = @($apps.DisplayName) + @($procs.Name) + @((Get-CimInstance Win32_Service).DisplayName) |
  Where-Object { $_ -match $watch } | ForEach-Object { $matches[0] } | Sort-Object -Unique
if (!$found) { "  none found" }
foreach ($f in $found) {
  $run = if ($procs | Where-Object { $_.Name -match $f -or $_.Company -match $f }) { 'RUNNING now' } else { 'installed, not running' }
  "  !! $f  ($run)"
}
if ($found) { "  -> fine if YOU or your employer installed it. If not, uninstall it (Settings > Apps) and change your passwords." }

# ---- [2] hidden autostarts ----
"`n[2] Things that start by themselves but are NOT in Task Manager's Startup tab"
"  Scheduled tasks (non-Microsoft):"
Get-ScheduledTask -EA SilentlyContinue | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.State -ne 'Disabled' } | ForEach-Object {
  $exe  = Get-Exe $_.Actions[0].Execute
  $when = ($_.Triggers | ForEach-Object { $_.CimClass.CimClassName -replace 'MSFT_Task|Trigger' } | Where-Object { $_ } | Sort-Object -Unique) -join ','
  "    {0,-45} [{1}] {2}  <{3}>" -f $_.TaskName, $(if ($when) { $when } else { 'manual' }), $exe,
    $(if ($_.Actions[0].Execute) { Get-Signer $exe } else { 'COM handler' })
}
"  Auto-start services (non-Windows):"
Get-CimInstance Win32_Service | Where-Object { $_.StartMode -eq 'Auto' -and $_.PathName -and (Get-Exe $_.PathName) -notlike "$env:windir\*" } |
  Sort-Object DisplayName | ForEach-Object {
    $exe = Get-Exe $_.PathName
    "    {0,-45} {1,-8} <{2}>" -f $_.DisplayName, $_.State, (Get-Signer $exe)
  }
"  -> UNSIGNED or FILE MISSING entries deserve a look. Ask before removing anything."

# ---- [3] hidden background apps ----
"`n[3] Background apps with no window (not Microsoft), by memory"
$procs | Where-Object { $_.Path -and $_.MainWindowHandle -eq 0 -and $_.Company -notmatch 'Microsoft' } |
  Group-Object Name | ForEach-Object { [pscustomobject]@{ N = $_.Name; C = $_.Group[0].Company; Mb = ($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB } } |
  Sort-Object Mb -Descending | Select-Object -First 10 | ForEach-Object { "    {0,6:N0} MB  {1}  ({2})" -f $_.Mb, $_.N, $(if ($_.C) { $_.C } else { 'no company info' }) }

# ---- [4] ghost devices / unused drivers ----
"`n[4] Leftover drivers and ghost devices"
$ghost = Get-PnpDevice -EA SilentlyContinue | Where-Object Present -eq $false
"  $(@($ghost).Count) ghost devices (unplugged/old hardware Windows remembers) - normal, mostly old USB/monitors"
$used = (Get-CimInstance Win32_PnPSignedDriver).InfName
# ponytail: parses English pnputil labels; non-English Windows shows nothing here
$pkgs = (pnputil /enum-drivers | Out-String) -split '\r?\n\s*\r?\n' | ForEach-Object {
  $h = @{}; foreach ($l in $_ -split '\r?\n') { if ($l -match '^\s*([^:]+?):\s+(.+)$') { $h[$matches[1]] = $matches[2].Trim() } }
  if ($h['Published Name']) { [pscustomobject]$h } }
# extension/APO packages layer on top of a device's main driver, so they never show as "in use" - skip them
$unused = @($pkgs | Where-Object { $used -notcontains $_.'Published Name' -and $_.'Class Name' -notmatch '^(Extension|AudioProcessingObject)$' })
$usedOrig = ($pkgs | Where-Object { $used -contains $_.'Published Name' }).'Original Name'
$old = @($unused | Where-Object { $usedOrig -contains $_.'Original Name' })
$orphan = @($unused | Where-Object { $usedOrig -notcontains $_.'Original Name' })
"  $($old.Count) older copies of drivers you still use (kept for rollback - harmless)"
"  $($orphan.Count) driver packages for hardware/software not connected now:"
$orphan | Group-Object 'Provider Name', 'Class Name' | Sort-Object Count -Descending | ForEach-Object {
  "    {0,3}x {1,-45} e.g. {2}" -f $_.Count, $_.Name, (($_.Group | Select-Object -First 3 | ForEach-Object { "$($_.'Published Name')=$($_.'Original Name')" }) -join ', ') }
"  -> most are for docks/cameras/printers you plug in sometimes, or other laptop models. Leftovers from"
"     software you uninstalled can be removed as admin: pnputil /delete-driver oemNN.inf /uninstall  - ask first"

# ---- [5] hidden space hogs ----
"`n[5] Hidden space users (over 100 MB)"
function Get-SizeMB($p) { [math]::Round(((Get-ChildItem -LiteralPath $p -Recurse -File -Force -EA SilentlyContinue | Measure-Object Length -Sum).Sum) / 1MB) }
$spots = [ordered]@{
  'Your temp files (safe to clean)'               = $env:TEMP
  'Windows temp (safe to clean)'                  = "$env:windir\Temp"
  'Windows Update downloads (safe to clean)'      = "$env:windir\SoftwareDistribution\Download"
  'Delivery Optimization cache (safe to clean)'   = "$env:windir\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache"
  'Crash dumps (safe to clean)'                   = "$env:LOCALAPPDATA\CrashDumps"
  'Error reports (safe to clean)'                 = "$env:ProgramData\Microsoft\Windows\WER"
  'Old Windows install - Windows.old'             = 'C:\Windows.old'
  'Recycle Bin'                                   = 'C:\$Recycle.Bin'
  'HP/Dell driver installers - C:\SWSetup'        = 'C:\SWSetup'
  'Downloads folder'                              = "$HOME\Downloads"
  'Driver store (do not delete by hand)'          = "$env:windir\System32\DriverStore\FileRepository"
}
$rows = foreach ($k in $spots.Keys) { if (Test-Path -LiteralPath $spots[$k] -EA SilentlyContinue) { [pscustomobject]@{ N = $k; Mb = Get-SizeMB $spots[$k] } } }
$rows += foreach ($f in 'hiberfil.sys', 'pagefile.sys', 'swapfile.sys') {
  $i = Get-Item "C:\$f" -Force -EA SilentlyContinue
  if ($i) { [pscustomobject]@{ N = "$f (system file - hiberfil goes away with: powercfg /h off)"; Mb = [math]::Round($i.Length / 1MB) } } }
$rows += Get-ChildItem "$env:LOCALAPPDATA\Packages\*\LocalState\ext4.vhdx", "$env:LOCALAPPDATA\Docker\wsl\*\*.vhdx" -Force -EA SilentlyContinue |
  ForEach-Object { [pscustomobject]@{ N = "WSL/Docker disk: $($_.FullName)"; Mb = [math]::Round($_.Length / 1MB) } }
$rows | Where-Object Mb -gt 100 | Sort-Object Mb -Descending | ForEach-Object { "  {0,7:N0} MB  {1}" -f $_.Mb, $_.N }
"  -> clean the safe ones: Settings > System > Storage > Temporary files"

# ---- [6] security ----
"`n[6] Security"
$mp = Get-MpComputerStatus -EA SilentlyContinue
if ($mp) {
  "  [{0}] Defender real-time protection" -f $(if ($mp.RealTimeProtectionEnabled) { 'ok' } else { '!!' })
  "  [{0}] Virus definitions {1} day(s) old" -f $(if ($mp.AntivirusSignatureAge -le 7) { 'ok' } else { '!!' }), $mp.AntivirusSignatureAge
} else {
  $av = (Get-CimInstance -Namespace root\SecurityCenter2 AntiVirusProduct -EA SilentlyContinue).displayName
  "  Defender not active; antivirus: $(if ($av) { $av -join ', ' } else { '!! NONE FOUND' })"
}
$threats = Get-MpThreatDetection -EA SilentlyContinue
"  " + $(if ($threats) { "!! $(@($threats).Count) past threat detection(s) - open Windows Security > Protection history" }
         elseif ($isAdmin) { '[ok] no past threats' } else { 'threat history needs admin' })
$hosts = Get-Content "$env:windir\System32\drivers\etc\hosts" -EA SilentlyContinue | Where-Object { $_ -match '^\s*[^#\s]' }
"  " + $(if ($hosts) { "!! hosts file redirects $(@($hosts).Count) site(s): $(($hosts | Select-Object -First 5) -join ' | ')" } else { '[ok] hosts file clean' })
$net = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
"  " + $(if ($net.ProxyEnable -eq 1 -or $net.AutoConfigURL) { "!! web traffic goes through a proxy: $($net.ProxyServer)$($net.AutoConfigURL) - fine only if you/your work set it" } else { '[ok] no proxy' })
"`nReport only - nothing was changed."
