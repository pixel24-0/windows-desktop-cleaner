<#
.SYNOPSIS
  Windows Desktop Cleaner & File Manager for Windows 10 / 11 (all versions).

.DESCRIPTION
  Seven jobs, one tool, zero external dependencies:
    1. ORGANIZE  - classify Desktop/Downloads files into folders by type
    2. CLEAN     - safe junk cleanup (temp, caches, recycle bin, thumbnails)
    3. DEEP      - system scope (WU cache, WER) + optional restore point
    4. MANAGE    - large-file report, duplicate finder, empty-folder sweep
    5. REPORTS   - disk space overview, largest folders, startup apps
    6. PRIVACY   - clear recent files + jump lists (file-based, no registry)
    7. TASK      - install/remove a weekly scheduled cleanup task

  Safety model:
    - DryRun mode shows every planned action without touching a byte
    - every move is recorded in an undo manifest -> -Undo reverses it
    - deletions happen ONLY inside whitelisted paths, in-use files are skipped
    - shortcuts (.lnk) on the desktop are never moved, folders never merged
    - system-wide targets run only when elevated; browsers must be closed

  Runs on Windows PowerShell 5.1 (built into Win10/11) and PowerShell 7+.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\DesktopCleaner.ps1                # menu
  powershell -File .\DesktopCleaner.ps1 -Organize -DryRun                      # preview moves
  powershell -File .\DesktopCleaner.ps1 -Clean -Organize                       # full pass
  powershell -File .\DesktopCleaner.ps1 -Undo                                  # revert last organize
  powershell -File .\DesktopCleaner.ps1 -Weekly -NoPause                       # scheduled routine
  powershell -File .\DesktopCleaner.ps1 -Privacy -Space                        # privacy + reports
  powershell -File .\DesktopCleaner.ps1 -InstallTask                           # weekly auto-task
  powershell -File .\DesktopCleaner.ps1 -Deep -Checkpoint                      # system clean + restore point

.NOTES
  Project : Windows Desktop Cleaner
  Version : 1.1.0
  License : MIT
#>
[CmdletBinding()]
param(
    [switch]$Organize,          # sort Desktop into category folders
    [switch]$Clean,             # safe junk cleanup (user scope)
    [switch]$Deep,              # + system scope (WU cache, WER) - needs admin
    [switch]$Manage,            # large files + duplicates + empty folders
    [switch]$All,               # everything above
    [switch]$DryRun,            # show what WOULD happen, change nothing
    [switch]$Undo,              # revert the last organize operation
    [switch]$Report,            # print the last summary and exit
    [int]$OlderThan = 90,       # Downloads: files older than N days
    [int]$TopLarge = 20,        # large-file report size
    [int]$MinLargeMB = 100,     # large-file threshold (MB)
    [switch]$Privacy,           # clear recent files + jump lists (file-based)
    [switch]$Space,             # disk space + largest-folder report
    [switch]$Startup,           # startup apps report
    [switch]$Weekly,            # scheduled routine: organize + clean + privacy + report
    [switch]$InstallTask,       # register the weekly scheduled task
    [switch]$RemoveTask,        # unregister the scheduled task
    [switch]$Checkpoint,        # restore point before deep clean
    [int]$MinDupMB = 1,         # duplicate finder: ignore files under N MB
    [switch]$NoPause            # for automation - do not wait for a key
)

# ---------------------------------------------------------------- guards ----
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Host "Windows PowerShell 5.1+ required." -ForegroundColor Red; exit 1
}
if ($PSVersionTable.Platform -eq 'Win32NT' -or $env:OS -eq 'Windows_NT') { }
else {
    Write-Host "This tool is Windows-only." -ForegroundColor Red; exit 1
}

$ErrorActionPreference = 'SilentlyContinue'
$script:DryRun     = [bool]$DryRun
$script:Moved      = 0
$script:MovedBytes = [int64]0
$script:Deleted    = 0
$script:FreedBytes = [int64]0
$script:Skipped    = 0
$script:Quiet      = $false
$script:FreeBefore = [int64]0
$script:FreeAfter  = [int64]0
$script:UndoFile   = $null

$script:AppDir  = Join-Path $env:LOCALAPPDATA 'DesktopCleaner'
$script:LogDir  = Join-Path $script:AppDir 'logs'
$script:UndoDir = Join-Path $script:AppDir 'undo'
foreach ($d in @($script:AppDir, $script:LogDir, $script:UndoDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}
$stamp   = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$script:LogFile = Join-Path $script:LogDir "session_$stamp.log"

# ------------------------------------------------------------- settings ----
# user-editable exclusions: nothing matching these is ever touched
$script:Excludes = @('desktop.ini', 'thumbs.db', '*.tmp.lock', '$RECYCLE.BIN')

# desktop / downloads category map (extension -> folder name)
$script:Categories = [ordered]@{
    'Images'     = @('.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.svg', '.ico', '.tif', '.tiff', '.heic', '.raw', '.psd', '.ai')
    'Videos'     = @('.mp4', '.mkv', '.avi', '.mov', '.wmv', '.flv', '.webm', '.m4v', '.mpg', '.mpeg', '.3gp', '.ts')
    'Music'      = @('.mp3', '.wav', '.flac', '.aac', '.ogg', '.m4a', '.wma', '.opus', '.mid')
    'Documents'  = @('.pdf', '.doc', '.docx', '.xls', '.xlsx', '.ppt', '.pptx', '.txt', '.rtf', '.odt', '.ods', '.odp', '.md', '.csv', '.one', '.epub')
    'Archives'   = @('.zip', '.rar', '.7z', '.tar', '.gz', '.bz2', '.xz', '.iso', '.cab')
    'Installers' = @('.exe', '.msi', '.msix', '.appx', '.bat', '.cmd', '.ps1')
    'Code'       = @('.py', '.js', '.ts', '.html', '.css', '.java', '.c', '.cpp', '.cs', '.go', '.rs', '.php', '.rb', '.sql', '.json', '.xml', '.yml', '.yaml', '.sh')
    'Fonts'      = @('.ttf', '.otf', '.woff', '.woff2', '.fon')
}

# safe user-scope junk targets  (path pattern, label, depth)
$script:JunkUser = @(
    , @("$env:TEMP\*",                                        'User temp files',            1)
    , @("$env:LOCALAPPDATA\Temp\*",                           'LocalAppData temp',          1)
    , @("$env:LOCALAPPDATA\Microsoft\Windows\INetCache\*",    'IE/Edge INet cache',         1)
    , @("$env:LOCALAPPDATA\Microsoft\Windows\Explorer\thumbcache_*.db", 'Thumbnail caches', 1)
    , @("$env:LOCALAPPDATA\CrashDumps\*",                     'Application crash dumps',    1)
    , @("$env:LOCALAPPDATA\Microsoft\Windows\WebCache\*",     'Web cache database',         1)
    , @("$env:USERPROFILE\AppData\Local\Packages\*\TempState\*", 'UWP app temp state',     2)
)

# elevated junk targets (Win10 1507+ / Win11, all builds)
$script:JunkSystem = @(
    , @("$env:SystemRoot\Temp\*",                             'Windows temp',               1)
    , @("$env:SystemRoot\SoftwareDistribution\Download\*",    'Windows Update download cache', 1)
    , @("$env:SystemRoot\LiveKernelReports\*",                'Live kernel reports',        1)
    , @("$env:SystemRoot\Minidump\*",                         'Minidumps',                  1)
    , @("$env:ProgramData\Microsoft\Windows\WER\*",           'Windows Error Reporting',    2)
    , @("$env:SystemRoot\Logs\CBS\*.log",                     'CBS logs',                   1)
    , @("$env:SystemRoot\Panther\UnattendGC\*",              'Setup unattend leftovers',   1)
)

# browser caches - cleaned only when the browser is not running
$script:BrowserCaches = @(
    , @('msedge',  "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache*")
    , @('chrome',  "$env:LOCALAPPDATA\Google\Chrome\User Data\*\Cache*")
    , @('firefox', "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles\*\cache2")
)

# privacy wipe targets - FILE-BASED only (recent docs, jump lists); no registry
$script:PrivacyTargets = @(
    , @("$env:APPDATA\Microsoft\Windows\Recent\*",    'Recent files + jump lists', 1)
    , @("$env:LOCALAPPDATA\Microsoft\Windows\Burn\*", 'Disc burning staging',      1)
)

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# -------------------------------------------------------------- logging ----
function Write-Log {
    param([string]$Message, [string]$Level = 'INFO', [ConsoleColor]$Color = 'Gray')
    $line = "{0} [{1,-5}] {2}" -f (Get-Date -Format 'HH:mm:ss'), $Level, $Message
    Add-Content -Path $script:LogFile -Value $line -Encoding UTF8
    if (-not $script:Quiet) {
        Write-Host $line -ForegroundColor $Color
    }
}

function Format-Size {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}

function Test-Excluded {
    param([string]$Name)
    foreach ($pat in $script:Excludes) {
        if ($Name -like $pat) { return $true }
    }
    return $false
}

function Get-SystemDriveFree {
    $d = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $env:SystemDrive) -ErrorAction SilentlyContinue
    if ($d) { return [int64]$d.FreeSpace }
    return [int64]0
}

function Get-FolderSizeBytes {
    param([string]$Path)
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
        Measure-Object -Property Length -Sum).Sum
    if ($null -eq $sum) { return [int64]0 }
    return [int64]$sum
}

# ------------------------------------------------------ external config ----
# optional config.json next to the script: exclusions + default thresholds
$script:ConfigPath = Join-Path $PSScriptRoot 'config.json'
if (Test-Path $script:ConfigPath) {
    try {
        $cfg = Get-Content -Path $script:ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($cfg.excludes) { $script:Excludes = @($cfg.excludes) }
        if (-not $PSBoundParameters.ContainsKey('OlderThan') -and $cfg.settings.downloads_older_than_days) { $OlderThan  = [int]$cfg.settings.downloads_older_than_days }
        if (-not $PSBoundParameters.ContainsKey('MinLargeMB') -and $cfg.settings.large_file_min_mb) { $MinLargeMB = [int]$cfg.settings.large_file_min_mb }
        if (-not $PSBoundParameters.ContainsKey('TopLarge')   -and $cfg.settings.large_file_top)    { $TopLarge   = [int]$cfg.settings.large_file_top }
        if (-not $PSBoundParameters.ContainsKey('MinDupMB')   -and $cfg.settings.duplicate_min_mb)  { $MinDupMB   = [int]$cfg.settings.duplicate_min_mb }
    } catch {
        Write-Log 'config.json unreadable - built-in defaults in use' 'WARN ' DarkYellow
    }
}

# ------------------------------------------------- safe file operations ----
function Add-UndoEntry {
    param([string]$From, [string]$To)
    if ($null -eq $script:UndoFile) {
        $script:UndoFile = Join-Path $script:UndoDir "undo_$stamp.json"
        @{ started = (Get-Date -Format 's'); moves = @() } |
            ConvertTo-Json | Set-Content -Path $script:UndoFile -Encoding UTF8
    }
    $manifest = Get-Content -Path $script:UndoFile -Raw | ConvertFrom-Json
    $entry = @{ from = $From; to = $To }
    $moves = @($manifest.moves) + @($entry)
    @{ started = $manifest.started; moves = $moves } |
        ConvertTo-Json -Depth 4 | Set-Content -Path $script:UndoFile -Encoding UTF8
}

function Move-FileSafe {
    param([string]$Path, [string]$DestDir)
    $file = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $file) { return $false }
    if (Test-Excluded $file.Name) { $script:Skipped++; return $false }

    if (-not (Test-Path -LiteralPath $DestDir)) {
        if ($script:DryRun) { Write-Log "DRY-RUN would create: $DestDir" 'DRY ' Cyan }
        else { New-Item -ItemType Directory -Path $DestDir -Force | Out-Null }
    }
    $dest = Join-Path $DestDir $file.Name
    $i = 1
    while (Test-Path -LiteralPath $dest) {
        $dest = Join-Path $DestDir ("{0} ({1}){2}" -f $file.BaseName, $i, $file.Extension)
        $i++
    }
    if ($script:DryRun) {
        Write-Log ("DRY-RUN move: {0} -> {1}" -f $file.Name, $DestDir) 'DRY ' Cyan
        $script:Moved++; $script:MovedBytes += $file.Length
        return $true
    }
    try {
        Move-Item -LiteralPath $Path -Destination $dest -Force -ErrorAction Stop
        Add-UndoEntry -From $Path -To $dest
        $script:Moved++; $script:MovedBytes += $file.Length
        Write-Log ("moved: {0} -> {1}" -f $file.Name, $DestDir) 'MOVE' DarkCyan
        return $true
    } catch {
        $script:Skipped++
        Write-Log ("skip (locked?): {0} - {1}" -f $file.Name, $_.Exception.Message) 'SKIP' DarkYellow
        return $false
    }
}

function Remove-PathSafe {
    param([string]$Path, [string]$Label)
    $item = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $item) { return }
    if (Test-Excluded $item.Name) { return }
    $size = if ($item.PSIsContainer) {
        (Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum
    } else { $item.Length }
    if ($null -eq $size) { $size = 0 }

    if ($script:DryRun) {
        Write-Log ("DRY-RUN delete: {0} ({1})" -f $Path, (Format-Size $size)) 'DRY ' Cyan
        $script:FreedBytes += $size; $script:Deleted++
        return
    }
    try {
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
        $script:FreedBytes += $size; $script:Deleted++
        Write-Log ("deleted {0}: {1} ({2})" -f $Label, $item.Name, (Format-Size $size)) 'DEL ' DarkYellow
    } catch {
        $script:Skipped++
        Write-Log ("locked, skipped: {0}" -f $item.Name) 'SKIP' DarkYellow
    }
}

# ------------------------------------------------------------- organize ----
function Get-CategoryFor {
    param([string]$Extension)
    foreach ($cat in $script:Categories.Keys) {
        if ($script:Categories[$cat] -contains $Extension.ToLower()) { return $cat }
    }
    return 'Other'
}

function Invoke-DesktopOrganize {
    $desktops = @([Environment]::GetFolderPath('Desktop'), "$env:PUBLIC\Desktop") |
        Select-Object -Unique
    foreach ($desk in $desktops) {
        if (-not (Test-Path $desk)) { continue }
        Write-Host ""
        Write-Host ("  Desktop: {0}" -f $desk) -ForegroundColor White
        $files = Get-ChildItem -LiteralPath $desk -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -ne '.lnk' -and -not (Test-Excluded $_.Name) }
        foreach ($f in $files) {
            $cat = Get-CategoryFor $f.Extension
            Move-FileSafe -Path $f.FullName -DestDir (Join-Path $desk $cat)
        }
        if ($files.Count -eq 0) { Write-Log 'desktop already tidy' 'OK  ' Green }
    }
}

function Invoke-DownloadsOrganize {
    param([int]$Days)
    $dl = Join-Path $env:USERPROFILE 'Downloads'
    if (-not (Test-Path $dl)) { return }
    $cut = (Get-Date).AddDays(-$Days)
    $files = Get-ChildItem -LiteralPath $dl -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cut -and -not (Test-Excluded $_.Name) }
    Write-Host ""
    Write-Host ("  Downloads: {0} file(s) older than {1} days" -f $files.Count, $Days) -ForegroundColor White
    foreach ($f in $files) {
        $cat = Get-CategoryFor $f.Extension
        Move-FileSafe -Path $f.FullName -DestDir (Join-Path $dl ("Archive_" + (Get-Date -Format 'yyyy-MM') + "\" + $cat))
    }
}

# --------------------------------------------------------------- clean ----
function Clear-Junk {
    param([string]$Scope)
    $targets = if ($Scope -eq 'system') { $script:JunkSystem } else { $script:JunkUser }
    Write-Host ""
    Write-Host ("  {0}-scope cleanup" -f $Scope) -ForegroundColor White
    foreach ($t in $targets) {
        $pattern = $t[0]; $label = $t[1]
        $items = Get-ChildItem -Path $pattern -Force -ErrorAction SilentlyContinue
        foreach ($i in $items) { Remove-PathSafe -Path $i.FullName -Label $label }
    }
    if ($Scope -eq 'user') {
        # recycle bin (5.1 cmdlet, per-user, safe)
        if ($script:DryRun) {
            Write-Log 'DRY-RUN would empty the Recycle Bin' 'DRY ' Cyan
        } else {
            try {
                Clear-RecycleBin -Force -ErrorAction Stop
                Write-Log 'recycle bin emptied' 'DEL ' DarkYellow
            } catch { Write-Log 'recycle bin: nothing or locked' 'SKIP' DarkYellow }
        }
        # DNS cache flush
        if (-not $script:DryRun) {
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            Write-Log 'DNS resolver cache flushed' 'OK  ' Green
        }
    }
    if ($Scope -eq 'system' -and -not $script:DryRun) {
        # stop update services, purge download cache, restart them
        try {
            Stop-Service wuauserv, bits -Force -ErrorAction SilentlyContinue
            Get-ChildItem "$env:SystemRoot\SoftwareDistribution\Download" -Force -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            Start-Service bits, wuauserv -ErrorAction SilentlyContinue
            Write-Log 'Windows Update download cache purged' 'DEL ' DarkYellow
        } catch { Write-Log 'WU cache purge failed' 'SKIP' DarkYellow }
    }
}

function Clear-BrowserCaches {
    Write-Host ""
    Write-Host "  Browser caches (only when the browser is closed)" -ForegroundColor White
    foreach ($b in $script:BrowserCaches) {
        $proc = $b[0]; $pattern = $b[1]
        $running = Get-Process -Name $proc -ErrorAction SilentlyContinue
        if ($running) {
            Write-Log ("{0} is running - cache skipped (close it and re-run)" -f $proc) 'SKIP' DarkYellow
            continue
        }
        $items = Get-ChildItem -Path $pattern -Force -ErrorAction SilentlyContinue
        foreach ($i in $items) { Remove-PathSafe -Path $i.FullName -Label "$proc cache" }
        if (-not $items) { Write-Log ("{0}: cache already clean" -f $proc) 'OK  ' Green }
    }
}

# ------------------------------------------------------------- privacy ----
function Clear-PrivacyItems {
    Write-Host ""
    Write-Host "  Privacy wipe (recent files + jump lists - file based, no registry)" -ForegroundColor White
    foreach ($t in $script:PrivacyTargets) {
        $items = Get-ChildItem -Path $t[0] -Force -ErrorAction SilentlyContinue
        foreach ($i in $items) { Remove-PathSafe -Path $i.FullName -Label $t[1] }
        if (-not $items) { Write-Log ("{0}: already clean" -f $t[1]) 'OK  ' Green }
    }
}

function New-RestorePointSafe {
    if ($script:DryRun) { Write-Log 'DRY-RUN would create a system restore point' 'DRY ' Cyan; return }
    try {
        Checkpoint-Computer -Description 'DesktopCleaner deep clean' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        Write-Log 'system restore point created' 'OK  ' Green
    } catch {
        Write-Log ("restore point skipped: {0}" -f $_.Exception.Message) 'SKIP' DarkYellow
        Write-Host '  (System Restore disabled, one point per 24 h, or PS7 - all harmless)' -ForegroundColor DarkYellow
    }
}

# -------------------------------------------------------------- manage ----
function Find-LargeFiles {
    param([int]$Top = 20, [int]$MinMB = 100)
    Write-Host ""
    Write-Host ("  Top {0} files over {1} MB in your profile:" -f $Top, $MinMB) -ForegroundColor White
    $roots = @("$env:USERPROFILE\Desktop", "$env:USERPROFILE\Documents",
               "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Videos", "$env:USERPROFILE\Pictures")
    $found = foreach ($r in $roots) {
        if (Test-Path $r) {
            Get-ChildItem -LiteralPath $r -Recurse -File -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Length -gt ($MinMB * 1MB) }
        }
    }
    $found | Sort-Object Length -Descending |
        Select-Object -First $Top |
        ForEach-Object {
            Write-Host ("    {0,10}  {1}" -f (Format-Size $_.Length), $_.FullName) -ForegroundColor Gray
            Add-Content -Path $script:LogFile -Value ("LARGE {0} {1}" -f $_.Length, $_.FullName) -Encoding UTF8
        }
    if (-not $found) { Write-Host '    (none found)' -ForegroundColor DarkGreen }
}

function Find-DuplicateFiles {
    param([int]$MinMB = 1)
    Write-Host ""
    Write-Host ("  Duplicate finder (Desktop + Downloads, files >= {0} MB, size-grouped then hashed)" -f $MinMB) -ForegroundColor White
    $files = @()
    foreach ($r in @("$env:USERPROFILE\Desktop", "$env:USERPROFILE\Downloads")) {
        if (Test-Path $r) {
            $files += Get-ChildItem -LiteralPath $r -Recurse -File -Force -ErrorAction SilentlyContinue
        }
    }
    $minBytes = $MinMB * 1MB
    $groups = $files | Group-Object Length | Where-Object { $_.Count -gt 1 -and [int64]$_.Name -ge $minBytes }
    $dupCount = 0; $dupBytes = [int64]0
    foreach ($g in $groups) {
        $hashes = @{}
        foreach ($f in $g.Group) {
            if ($f.Length -gt 200MB) { continue }   # keep hashing fast
            try {
                $h = Get-FileHash -LiteralPath $f.FullName -Algorithm MD5 -ErrorAction Stop
            } catch { continue }
            if ($hashes.ContainsKey($h.Hash)) {
                $dupCount++; $dupBytes += $f.Length
                Write-Host ("    DUP  {0}`n         == {1}" -f $f.FullName, $hashes[$h.Hash]) -ForegroundColor DarkYellow
                Add-Content -Path $script:LogFile -Value ("DUP {0} == {1}" -f $f.FullName, $hashes[$h.Hash]) -Encoding UTF8
            } else { $hashes[$h.Hash] = $f.FullName }
        }
    }
    if ($dupCount -eq 0) { Write-Host '    (no duplicates found)' -ForegroundColor DarkGreen }
    else { Write-Host ("    {0} duplicate(s), {1} reclaimable (report only - nothing deleted)" -f $dupCount, (Format-Size $dupBytes)) -ForegroundColor Yellow }
}

function Remove-EmptyFolders {
    foreach ($r in @("$env:USERPROFILE\Desktop", "$env:USERPROFILE\Downloads")) {
        if (-not (Test-Path $r)) { continue }
        Get-ChildItem -LiteralPath $r -Recurse -Directory -Force -ErrorAction SilentlyContinue |
            Sort-Object { $_.FullName.Length } -Descending |
            ForEach-Object {
                if (-not (Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue)) {
                    Remove-PathSafe -Path $_.FullName -Label 'empty folder'
                }
            }
    }
}

# ------------------------------------------------------------ reports ----
function Show-SpaceReport {
    Write-Host ""
    Write-Host "  Disk space overview" -ForegroundColor White
    $disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue
    foreach ($d in $disks) {
        $total = [int64]$d.Size; $free = [int64]$d.FreeSpace
        if ($total -le 0) { continue }
        $usedPct = [math]::Round((($total - $free) / $total) * 100, 1)
        Write-Host ("    {0}  {1} used / {2}  ({3}% full, {4} free)" -f $d.DeviceID, (Format-Size ($total - $free)), (Format-Size $total), $usedPct, (Format-Size $free)) -ForegroundColor Gray
    }
    Write-Host ""
    Write-Host "  Largest folders in your profile (report only)" -ForegroundColor White
    $rows = @()
    foreach ($base in @($env:USERPROFILE, $env:LOCALAPPDATA)) {
        if (-not (Test-Path $base)) { continue }
        $dirs = Get-ChildItem -LiteralPath $base -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) }
        foreach ($dir in $dirs) {
            $rows += [pscustomobject]@{ Folder = $dir.FullName.Replace($env:USERPROFILE, '~'); Bytes = Get-FolderSizeBytes -Path $dir.FullName }
        }
    }
    $rows | Sort-Object Bytes -Descending | Select-Object -First 12 | ForEach-Object {
        Write-Host ("    {0,10}  {1}" -f (Format-Size $_.Bytes), $_.Folder) -ForegroundColor Gray
        Add-Content -Path $script:LogFile -Value ("SPACE {0} {1}" -f $_.Bytes, $_.Folder) -Encoding UTF8
    }
    Write-Host '    (report only - nothing deleted; check the big ones yourself)' -ForegroundColor DarkGreen
}

function Find-StartupItems {
    Write-Host ""
    Write-Host "  Startup apps (report only - disable via Task Manager > Startup)" -ForegroundColor White
    $count = 0
    foreach ($k in @(
        , @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'current user')
        , @('HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'all users')
    )) {
        $props = Get-ItemProperty -Path $k[0] -ErrorAction SilentlyContinue
        if ($null -eq $props) { continue }
        foreach ($p in $props.PSObject.Properties) {
            if ($p.Name -like 'PS*') { continue }
            $count++
            Write-Host ("    [{0}] {1} = {2}" -f $k[1], $p.Name, $p.Value) -ForegroundColor Gray
            Add-Content -Path $script:LogFile -Value ("STARTUP {0} = {1}" -f $p.Name, $p.Value) -Encoding UTF8
        }
    }
    foreach ($sf in @(
        (Join-Path $env:APPDATA     'Microsoft\Windows\Start Menu\Programs\Startup'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp')
    )) {
        foreach ($i in (Get-ChildItem -LiteralPath $sf -File -Force -ErrorAction SilentlyContinue)) {
            $count++
            Write-Host ("    [startup folder] {0}" -f $i.Name) -ForegroundColor Gray
        }
    }
    if ($count -eq 0) { Write-Host '    (no auto-start entries found)' -ForegroundColor DarkGreen }
    else { Write-Host ("    {0} auto-start entry(ies) found" -f $count) -ForegroundColor DarkGreen }
}

function Register-CleanupTask {
    param([switch]$Remove)
    $taskName = 'WindowsDesktopCleaner Weekly'
    if ($Remove) {
        if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            Write-Log ("weekly task '{0}' removed" -f $taskName) 'OK  ' Green
        } else {
            Write-Host ("  no scheduled task '{0}' found" -f $taskName) -ForegroundColor Yellow
        }
        return
    }
    $action   = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ("-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"{0}`" -Weekly -NoPause" -f $PSCommandPath)
    $trigger  = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 12:00
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 2)
    try {
        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Description 'Weekly desktop organize + safe junk cleanup (Windows Desktop Cleaner)' -Force -ErrorAction Stop | Out-Null
        Write-Log ("weekly task installed: Monday 12:00 -> {0} -Weekly" -f $PSCommandPath) 'OK  ' Green
        Write-Host '  runs as your user, no admin needed (user-scope only). Change the time in taskschd.msc.' -ForegroundColor Gray
    } catch {
        Write-Log ("task install failed: {0}" -f $_.Exception.Message) 'SKIP' DarkYellow
        Write-Host '  install from an elevated window if policy blocks user tasks' -ForegroundColor DarkYellow
    }
}

# ----------------------------------------------------------------- undo ----
function Invoke-Undo {
    $latest = Get-ChildItem -Path $script:UndoDir -Filter 'undo_*.json' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $latest) { Write-Host 'Nothing to undo.' -ForegroundColor Yellow; return }
    $manifest = Get-Content -LiteralPath $latest.FullName -Raw | ConvertFrom-Json
    Write-Host ("Undo {0} move(s) from {1}" -f @($manifest.moves).Count, $manifest.started) -ForegroundColor White
    $reverted = 0
    foreach ($m in (@($manifest.moves) | Sort-Object -Property to -Descending)) {
        if (Test-Path -LiteralPath $m.to) {
            $parent = Split-Path -Parent $m.from
            if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            Move-Item -LiteralPath $m.to -Destination $m.from -Force
            $reverted++
        }
    }
    # remove now-empty category folders created by the organize pass
    foreach ($desk in @([Environment]::GetFolderPath('Desktop'), "$env:PUBLIC\Desktop")) {
        foreach ($cat in $script:Categories.Keys) {
            $dir = Join-Path $desk $cat
            if (Test-Path -LiteralPath $dir) {
                if (-not (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
                    Remove-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
    Remove-Item -LiteralPath $latest.FullName -Force -ErrorAction SilentlyContinue
    Write-Host ("  reverted {0} file(s).{1}" -f $reverted, [Environment]::NewLine) -ForegroundColor Green
}

# -------------------------------------------------------------- summary ----
function Show-Summary {
    $freed = if ($script:DryRun) { ' (dry-run: nothing actually changed)' } else { '' }
    Write-Host ""
    Write-Host '  ================= SUMMARY =================' -ForegroundColor White
    Write-Host ("   files organized : {0}  ({1}){2}" -f $script:Moved, (Format-Size $script:MovedBytes), $freed) -ForegroundColor Green
    Write-Host ("   items deleted   : {0}  ({1})" -f $script:Deleted, (Format-Size $script:FreedBytes)) -ForegroundColor Green
    Write-Host ("   skipped (locked): {0}" -f $script:Skipped) -ForegroundColor DarkYellow
    if ($script:FreeBefore -gt 0) {
        $script:FreeAfter = Get-SystemDriveFree
        $delta = $script:FreeAfter - $script:FreeBefore
        $gain = if ($delta -gt 0) { "  (+{0} reclaimed)" -f (Format-Size $delta) } else { '' }
        Write-Host ("   disk {0} free    : {1} -> {2}{3}" -f $env:SystemDrive, (Format-Size $script:FreeBefore), (Format-Size $script:FreeAfter), $gain) -ForegroundColor Green
    }
    Write-Host ("   log file        : {0}" -f $script:LogFile) -ForegroundColor Gray
    if ($script:UndoFile -and (Test-Path $script:UndoFile)) {
        Write-Host ("   undo manifest   : {0}" -f $script:UndoFile) -ForegroundColor Gray
        Write-Host '   revert with    : powershell -File .\DesktopCleaner.ps1 -Undo' -ForegroundColor Gray
    }
    Write-Host '  ============================================' -ForegroundColor White
}

# ----------------------------------------------------------- dispatcher ----
function Invoke-Task {
    param([string]$Task)
    switch ($Task) {
        'organize' {
            Invoke-DesktopOrganize
            Invoke-DownloadsOrganize -Days $OlderThan
        }
        'clean' {
            $script:FreeBefore = Get-SystemDriveFree
            Clear-Junk -Scope 'user'
            Clear-BrowserCaches
        }
        'deep' {
            if (-not $IsAdmin) {
                Write-Host '  deep clean needs Administrator rights - relaunch elevated.' -ForegroundColor Red
            } else {
                if ($script:FreeBefore -eq 0) { $script:FreeBefore = Get-SystemDriveFree }
                if ($Checkpoint) { New-RestorePointSafe }
                Clear-Junk -Scope 'system'
            }
        }
        'manage' {
            Find-LargeFiles -Top $TopLarge -MinMB $MinLargeMB
            Find-DuplicateFiles -MinMB $MinDupMB
            Remove-EmptyFolders
        }
        'privacy' { Clear-PrivacyItems }
        'space'   { Show-SpaceReport }
        'startup' { Find-StartupItems }
    }
}

function Show-Menu {
    Write-Host ''
    Write-Host '  ============= Windows Desktop Cleaner v1.1 ==========' -ForegroundColor Cyan
    Write-Host ("   mode: {0}   admin: {1}   PS: {2}" -f `
        ($(if ($script:DryRun) { 'DRY-RUN (no changes)' } else { 'LIVE' })), `
        $(if ($IsAdmin) { 'yes' } else { 'no' }), $PSVersionTable.PSVersion.ToString()) -ForegroundColor Gray
    Write-Host '  ======================================================' -ForegroundColor Cyan
    Write-Host '   1) Organize Desktop + Downloads'
    Write-Host '   2) Clean junk (user scope + browsers)'
    Write-Host '   3) Deep clean (system scope, needs admin)'
    Write-Host '   4) File manager (large files / duplicates / empty folders)'
    Write-Host '   5) Space report (disk usage + largest folders + startup apps)'
    Write-Host '   6) Privacy wipe (recent files + jump lists)'
    Write-Host '   7) Weekly auto-task: install / remove'
    Write-Host '   8) Run EVERYTHING (1+2+4)'
    Write-Host '   9) Undo last organize'
    Write-Host '  10) Toggle DRY-RUN mode'
    Write-Host '   0) Exit'
    Write-Host ''
}

# ------------------------------------------------------------------ main ----
Write-Log ("DesktopCleaner start - PS {0} - admin: {1} - dry-run: {2}" -f `
    $PSVersionTable.PSVersion, $IsAdmin, $script:DryRun) 'INFO' Cyan

if ($Report) {
    Get-Content -Path $script:LogFile -ErrorAction SilentlyContinue
    exit 0
}

if ($Undo) { Invoke-Undo; if (-not $NoPause) { Read-Host 'Enter to close' | Out-Null }; exit 0 }

if ($InstallTask -or $RemoveTask) {
    Register-CleanupTask -Remove:$RemoveTask
    if (-not $NoPause) { Read-Host 'Enter to close' | Out-Null }
    exit 0
}

$plan = @()
if     ($Weekly) { $plan = @('organize', 'clean', 'privacy', 'space') }
elseif ($All)    { $plan = @('organize', 'clean', 'manage') }
elseif ($Organize -or $Clean -or $Deep -or $Manage -or $Privacy -or $Space -or $Startup) {
    if ($Organize) { $plan += 'organize' }
    if ($Clean)    { $plan += 'clean' }
    if ($Deep)     { $plan += 'deep' }
    if ($Manage)   { $plan += 'manage' }
    if ($Privacy)  { $plan += 'privacy' }
    if ($Space)    { $plan += 'space' }
    if ($Startup)  { $plan += 'startup' }
} else {
    # interactive menu loop
    while ($true) {
        Show-Menu
        $c = Read-Host '  choose'
        switch ($c) {
            '1'  { Invoke-Task 'organize' }
            '2'  { Invoke-Task 'clean' }
            '3'  { Invoke-Task 'deep' }
            '4'  { Invoke-Task 'manage' }
            '5'  { Invoke-Task 'space'; Invoke-Task 'startup' }
            '6'  { Invoke-Task 'privacy' }
            '7'  { $a = Read-Host '  (i)nstall weekly task or (r)emove'; if ($a -eq 'i') { Register-CleanupTask } elseif ($a -eq 'r') { Register-CleanupTask -Remove } }
            '8'  { Invoke-Task 'organize'; Invoke-Task 'clean'; Invoke-Task 'manage' }
            '9'  { Invoke-Undo }
            '10' { $script:DryRun = -not $script:DryRun }
            '0'  { Show-Summary; exit 0 }
        }
        Show-Summary
    }
}

foreach ($t in $plan) { Invoke-Task $t }
Show-Summary
if (-not $NoPause) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null }
