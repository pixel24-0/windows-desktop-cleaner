# windows-desktop-cleaner

[![CI](https://github.com/pixel24-0/windows-desktop-cleaner/actions/workflows/ci.yml/badge.svg)](https://github.com/pixel24-0/windows-desktop-cleaner/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-3fb950.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-1.1.0-5391fe.svg)](https://github.com/pixel24-0/windows-desktop-cleaner/releases)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-blue.svg)](#install)
[![PS](https://img.shields.io/badge/PowerShell-5.1%20%2F%207-5391fe.svg)](#install)

**One-click desktop cleaner + file manager for Windows 10 & 11 (every version, from 1507 to the latest 24H2).** Seven real jobs in one PowerShell tool — zero external dependencies, works offline, ships with dry-run and a full undo:

```
   ORGANIZE   Desktop + Downloads sorted into folders by type (Images, Videos,
              Documents, Archives, Installers, Code, Fonts…) — shortcuts stay,
              collisions auto-renamed, every move logged and reversible

   CLEAN      safe junk cleanup: user temp, LocalAppData temp, thumbnail caches,
              INet/Web cache, crash dumps, UWP TempState, Recycle Bin, DNS cache,
              browser caches (only when the browser is closed)
              + deep clean (elevated): Windows temp, Windows Update download
              cache (services stopped/started cleanly), WER, CBS logs, minidumps

   MANAGE     top-N largest files report, real duplicate finder (size-grouped
              then MD5-verified, files >= 1 MB for speed), empty-folder
              sweep — report-first, never silently destructive

   REPORTS    disk space overview per drive, the 12 largest folders in
              your profile (AppData included), startup apps inventory —
              report-only, nothing touched

   PRIVACY    one-flag wipe of recent files + jump lists + disc-burn
              staging — file-based only, the registry is never touched

   TASK       install/remove a weekly scheduled task with one command
              (Monday noon, your own account, no admin) that runs
              organize + clean + privacy + report
```

> <img src="assets/shir-o-khorshid.svg" width="28" alt="Shir-o-Khorshid" valign="middle"> راهنمای فارسی: [README-fa.md](README-fa.md)

## Install

```bat
git clone https://github.com/pixel24-0/windows-desktop-cleaner.git
cd windows-desktop-cleaner
```

Then **right-click `Run-Cleaner.bat` → Run as administrator** — or double-click it and it will request elevation itself (UAC prompt). That's it: no install, no dependencies, works from a USB stick.

Command line (automation / scheduled task):

```bat
Run-Cleaner.bat                       interactive menu
Run-Cleaner.bat -All -DryRun          preview EVERYTHING, change nothing
Run-Cleaner.bat -Organize             sort desktop + downloads now
Run-Cleaner.bat -Clean -Deep          user junk + system junk (elevated)
Run-Cleaner.bat -Manage               large files / duplicates / empty folders
powershell -File DesktopCleaner.ps1 -Undo        revert the last organize
Run-Cleaner.bat -Weekly -NoPause      scheduled routine: organize + clean + privacy + report
Run-Cleaner.bat -Space -Startup       disk space + startup apps report
Run-Cleaner.bat -Privacy              wipe recent files + jump lists
powershell -File DesktopCleaner.ps1 -InstallTask            install the weekly task
powershell -File DesktopCleaner.ps1 -Deep -Checkpoint       system clean + restore point
```

Or directly:

```powershell
powershell -ExecutionPolicy Bypass -File .\DesktopCleaner.ps1 -All
```

## Safety model

* **Dry-run first** — `-DryRun` (or menu option 10) prints every planned move/delete; nothing is touched.
* **Undo everything** — each organize pass writes an undo manifest (`%LOCALAPPDATA%\DesktopCleaner\undo\`); `-Undo` restores every file to its exact original path and removes the now-empty category folders.
* **Whitelist-only deletions** — junk cleanup touches only the hardcoded temp/cache paths in the script; it never walks `C:\Windows` generically, never touches `Program Files`, user documents, or registry.
* **Locked files are skipped**, not forced — every operation is wrapped in try/catch and logged.
* **Browsers must be closed** — Edge/Chrome/Firefox caches are cleaned only when their process is not running, so session data is never corrupted.
* **Shortcuts stay** — `.lnk` files are never moved; category folders are created only when there is something to put in them.
* **Windows Update cache is purged properly** — `wuauserv`/`bits` are stopped, the download cache cleared, services restarted. No `rd /s /q` against live services.
* **Optional restore point** — `-Checkpoint` creates a System Restore point before system-scope cleanup runs.
* **Reclaim accounting** — the summary shows how many bytes each run freed and the system drive's free-space delta.
* Everything is logged to `%LOCALAPPDATA%\DesktopCleaner\logs\session_*.log`.

## What gets organized (and where)

| Folder | Extensions |
|---|---|
| `Images` | jpg jpeg png gif bmp webp svg ico tif heic raw psd ai … |
| `Videos` | mp4 mkv avi mov wmv flv webm m4v ts … |
| `Music` | mp3 wav flac aac ogg m4a opus … |
| `Documents` | pdf doc docx xls xlsx ppt pptx txt rtf md csv epub … |
| `Archives` | zip rar 7z tar gz iso cab … |
| `Installers` | exe msi msix appx bat cmd ps1 |
| `Code` | py js ts html css java c cpp cs go rs php rb sql json xml yml sh |
| `Fonts` | ttf otf woff woff2 fon |
| `Other` | anything unrecognized |

Downloads older than N days (default 90, `-OlderThan`) go to `Downloads\Archive_<yyyy-MM>\<Category>`.

`config.json` — add your own exclusion patterns and tune thresholds (`downloads_older_than_days`, `large_file_min_mb`, `duplicate_min_mb`, …); the script loads it at startup, command-line parameters always win, and nothing matching an exclusion is ever touched.

## Requirements

* Windows 10 (any build since 1507) or Windows 11 (any version) — x64/ARM64
* Windows PowerShell 5.1 (built in) or PowerShell 7+ — the script auto-detects both
* Administrator rights only for the deep-clean step (the rest works per-user)

## Tested

* CI parses the full script with the PowerShell **AST parser** on every push (catches any syntax error before you run it on Windows)
* PSScriptAnalyzer with the PSRecommendedRuleset
* Logic unit tests (`tests/run-tests.ps1`: category mapping, collision renaming, undo-manifest round-trip, junk-whitelist safety guard) run under pwsh on Ubuntu in CI

## License

MIT — [LICENSE](LICENSE). Project: **Windows Desktop Cleaner**.
