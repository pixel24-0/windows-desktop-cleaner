#requires -Version 5.1
# Logic unit tests for DesktopCleaner.ps1 - run under pwsh on any OS.
# The script refuses to run on non-Windows, so these tests extract its pure
# functions from the source text and exercise them in isolation instead.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repo = Split-Path -Parent $PSScriptRoot   # tests/ -> repo root
$src  = Get-Content -Raw -Encoding UTF8 (Join-Path $repo 'DesktopCleaner.ps1')
$script:pass = 0
$script:fail = 0

function Get-FunctionText {
    param([string]$Name)
    $m = [regex]::Match($src, "(?ms)function ${Name} \{.*?^\}")
    if (-not $m.Success) { throw "function '$Name' not found in DesktopCleaner.ps1" }
    return $m.Value
}
function Get-BlockText {
    param([string]$Pattern)
    $m = [regex]::Match($src, '(?ms)' + $Pattern)
    if (-not $m.Success) { throw "block not found: $Pattern" }
    return $m.Value
}
function Assert {
    param([bool]$Condition, [string]$What)
    if ($Condition) { $script:pass++; Write-Host "  PASS  $What" -ForegroundColor Green }
    else            { $script:fail++; Write-Host "  FAIL  $What" -ForegroundColor Red }
}

# ---------------------------------------------------------------- setup ----
Invoke-Expression (Get-BlockText '\$script:Excludes = @\([^\)]+\)')
Invoke-Expression (Get-BlockText '\$script:Categories = \[ordered\]@\{.*?^\}')
Invoke-Expression (Get-FunctionText 'Write-Log')
Invoke-Expression (Get-FunctionText 'Format-Size')
Invoke-Expression (Get-FunctionText 'Test-Excluded')
Invoke-Expression (Get-FunctionText 'Get-CategoryFor')
$script:LogFile = Join-Path ([IO.Path]::GetTempPath()) 'wdc-test.log'
$script:Quiet   = $true

# ------------------------------------------------- category mapping ----
Write-Host '== category mapping'
Assert ((Get-CategoryFor '.jpg')  -eq 'Images')    'jpg -> Images'
Assert ((Get-CategoryFor '.MP4')  -eq 'Videos')    'MP4 case-insensitive -> Videos'
Assert ((Get-CategoryFor '.docx') -eq 'Documents') 'docx -> Documents'
Assert ((Get-CategoryFor '.ps1')  -eq 'Installers') 'ps1 -> Installers'
Assert ((Get-CategoryFor '.zzz')  -eq 'Other')     'unknown -> Other'

# --------------------------------------------------- size formatting ----
Write-Host '== size formatting'
Assert ((Format-Size 500) -eq '500 B')  'bytes'
Assert ((Format-Size 2KB) -eq '2 KB')   'kilobytes'
Assert ((Format-Size 5MB) -eq '5.0 MB') 'megabytes'
Assert ((Format-Size ([int64]1536MB)) -eq '1.50 GB') 'gigabytes'

# --------------------------------------------------- exclusion guard ----
Write-Host '== exclusion guard'
Assert (Test-Excluded 'desktop.ini')        'desktop.ini excluded'
Assert (Test-Excluded 'THUMBS.DB')          'THUMBS.DB case-insensitive'
Assert (-not (Test-Excluded 'photo.jpg'))   'normal file allowed'

# ------------------------------- move + collision rename + undo manifest ----
Write-Host '== move + collision rename + undo manifest'
Invoke-Expression (Get-FunctionText 'Add-UndoEntry')
Invoke-Expression (Get-FunctionText 'Move-FileSafe')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('wdc-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $tmp 'src'), (Join-Path $tmp 'dst'), (Join-Path $tmp 'undo') -Force | Out-Null
Set-Content -Path (Join-Path $tmp 'src\a.txt') -Value 'new file'
Set-Content -Path (Join-Path $tmp 'dst\a.txt') -Value 'existing file'
$script:DryRun      = $false
$script:Moved       = 0
$script:MovedBytes  = [int64]0
$script:Skipped     = 0
$script:UndoDir     = Join-Path $tmp 'undo'
$script:UndoFile    = Join-Path $script:UndoDir 'undo_test.json'
@{ started = (Get-Date -Format 's'); moves = @() } |
    ConvertTo-Json | Set-Content -Path $script:UndoFile -Encoding UTF8

$ok = Move-FileSafe -Path (Join-Path $tmp 'src\a.txt') -DestDir (Join-Path $tmp 'dst')
Assert $ok                                             'move succeeded'
Assert (Test-Path (Join-Path $tmp 'dst\a (1).txt'))    'collision auto-renamed'
Assert (-not (Test-Path (Join-Path $tmp 'src\a.txt'))) 'source emptied'
$manifest = Get-Content -Raw -Path $script:UndoFile | ConvertFrom-Json
Assert (@($manifest.moves).Count -eq 1)                        'undo manifest has 1 entry'
Assert (@($manifest.moves)[0].from -match 'src[\\/]a\.txt$')       'manifest from-path correct'
Assert (@($manifest.moves)[0].to   -match 'dst[\\/]a \(1\)\.txt$') 'manifest to-path correct'

# ------------------------------------------- junk whitelist safety guard ----
Write-Host '== junk whitelist safety guard'
$allowed = '\$env:(TEMP|LOCALAPPDATA|APPDATA|USERPROFILE|SystemRoot|ProgramData)'
$bad = 0
foreach ($block in @(
    (Get-BlockText '\$script:JunkUser = @\(.*?^\)'),
    (Get-BlockText '\$script:JunkSystem = @\(.*?^\)'),
    (Get-BlockText '\$script:PrivacyTargets = @\(.*?^\)'),
    (Get-BlockText '\$script:BrowserCaches = @\(.*?^\)')
)) {
    foreach ($line in ($block -split "`n")) {
        if ($line -notmatch '@\("') { continue }          # only pattern lines
        if ($line -notmatch $allowed) { $bad++ }
    }
}
Assert ($bad -eq 0) "every junk/browser/privacy pattern lives under an allow-listed env root (bad=$bad)"

# --------------------------------------------------------------- cleanup ----
Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ''
Write-Host ('{0} passed, {1} failed' -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
exit 0
