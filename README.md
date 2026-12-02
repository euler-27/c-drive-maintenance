# C Drive Maintenance

A small Windows PowerShell utility for the junk that keeps eating your C: drive. Double-click, it cleans, it tells you how much space you got back. No installer, no dependencies.

---

## The problem

Your C: drive rarely fills up because of documents. It fills up because a handful of programs keep writing caches you never asked for:

- **Thunder** - online playback writes video fragments into `Temp`. One movie can be several GB. It also re-adds itself to autostart on every launch.
- **Doubao** - the client downloads update packages and never deletes them. Delete them and it downloads them again.
- **NVIDIA App** - driver and app update packages are often over 1 GB, left behind in `ProgramData`.
- **Visual Studio** - a cancelled install leaves its extracted temp folders behind forever.

The paths are annoying to find by hand, and they all grow back. This tool puts them on an allow-list so you can clear them in one click after boot.

## Quick start

1. Download this repository (or `git clone`).
2. Double-click `clean-c-drive.cmd`.
3. Read the summary, press any key to close.

Nothing to install. No administrator rights required - but a couple of targets need it, see below.

To put it on your desktop: right-click `clean-c-drive.cmd` -> Send to -> Desktop (create shortcut).

## The three entry points

| File | What it does | Needs admin |
|---|---|---|
| `clean-c-drive.cmd` | Daily cleanup + removes the Thunder autostart entry | No |
| `clean-c-drive-admin.cmd` | Also cleans NVIDIA packages and disables the NVIDIA auto-update task | Yes (UAC prompt) |
| `restore-settings.cmd` | Undoes every "block" action | No |

### What the normal mode cleans

| Target | Path |
|---|---|
| Thunder cloud playback cache | `%LOCALAPPDATA%\Temp\Thunder Network` |
| Thunder live update temp | `%LOCALAPPDATA%\Temp\XLLiveUD` |
| Doubao updater packages | `%LOCALAPPDATA%\Doubao\User Data\update` |

Plus: folders under `%LOCALAPPDATA%\Temp` that are older than one day, contain a `.vsix` file, and are larger than 100 MB - the leftovers of a cancelled Visual Studio install.

### What admin mode adds

| Target | Path |
|---|---|
| NVIDIA App update packages | `C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework` |
| NVIDIA driver downloads | `C:\ProgramData\NVIDIA Corporation\Downloader` |

It also disables the `NVIDIA App SelfUpdate_*` scheduled task so it stops downloading installers in the background.

## Safety boundaries

This tool deletes files, so the boundaries are deliberately narrow.

**A hard-coded guard list.** Any target that resolves into one of these directories (or below it) is skipped without a second thought:

```
%USERPROFILE%\Desktop
%USERPROFILE%\Documents
%USERPROFILE%\Downloads
%USERPROFILE%\Pictures
%USERPROFILE%\Videos
%USERPROFILE%\WPS Cloud Files
%USERPROFILE%\WPSDrive
%APPDATA%\kingsoft
C:\Windows\Installer
C:\Windows\WinSxS
C:\Windows\System32
C:\Program Files
C:\Program Files (x86)
C:\ProgramData\Microsoft\VisualStudio
```

**Allow-list only.** No full-disk scan, no "delete everything bigger than X", no registry changes beyond the autostart entry described above.

**Files in use are skipped.** If a program holds a file open, the delete fails, the script counts it and moves on. It never kills a process.

**No Recycle Bin.** Files are deleted outright, which is fine for caches that programs rebuild - but do not point `$Targets` at anything you care about.

## Reversibility

Every "block" action is backed up before it is applied:

| Action | Backup file |
|---|---|
| Removing an autostart entry | `backup\autostart_<name>.reg` |
| Disabling a scheduled task | `backup\scheduled-tasks.json` |

Run `restore-settings.cmd` and confirm with `Y`:

1. Every `.reg` backup is imported with `reg import`.
2. Every recorded task is re-enabled with `Enable-ScheduledTask`.

This does **not** bring back the deleted caches - they were rebuildable by design.

To uninstall completely, delete this folder. Nothing else is written to the system apart from the (reversible) registry value and task state.

## Logs

Each run writes a full log to `logs\run_<timestamp>_<mode>.log`, including how much each target freed and how many files were skipped. These are excluded from git.

## Customising

Open `maintenance.ps1` and add an entry to the `$Targets` array:

```powershell
@{ Label = 'Display name'; Path = 'C:\path\to\cache'; NeedAdmin = $false }
```

Before adding one, check two things: the directory holds **only** caches, and it is **not** inside anything on the `$Protected` list.

Other switches:

```powershell
.\maintenance.ps1 -Report    # report usage only, delete nothing
.\maintenance.ps1 -DryRun    # show what would be freed
.\maintenance.ps1 -Deep      # also clean NVIDIA shader cache and Windows Update downloads
.\maintenance.ps1 -Restore   # undo the block actions
```

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (built in - PowerShell 7 is not required)
- The script is plain ASCII, so it runs on any system code page, including Chinese Windows with the default GBK console

## Disclaimer

Provided as-is. Cleaning caches is safe, but **if you point `$Targets` somewhere else, the consequences are yours.** Run `-DryRun` first if you have modified anything.

## License

MIT
