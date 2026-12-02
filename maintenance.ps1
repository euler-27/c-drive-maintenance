param(
    [switch]$DryRun,
    [switch]$Restore,
    [switch]$Deep,
    [switch]$Report
)

$ErrorActionPreference = 'Continue'

# ============================================================
#  C Drive Maintenance
#  Design rules:
#    - Only clean directories on the allow-list below.
#    - Never touch work files (Desktop / Documents / Downloads / ...).
#    - Files in use are skipped, never force-killed.
#    - Every "block" action is backed up first, and can be undone
#      with restore-settings.cmd.
# ============================================================

$Root      = $PSScriptRoot
$BackupDir = Join-Path $Root 'backup'
$LogDir    = Join-Path $Root 'logs'
foreach ($d in @($Root, $BackupDir, $LogDir)) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

$Stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$LogFile = Join-Path $LogDir ("run_{0}_{1}.log" -f $Stamp, $(if ($Restore) { 'restore' } elseif ($Report) { 'report' } elseif ($DryRun) { 'dryrun' } else { 'cleanup' }))

function Log {
    param([string]$Msg, [string]$Color = 'Gray')
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Msg
    Write-Host $line -ForegroundColor $Color
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}

function Get-DirSize {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    $s = (Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($null -eq $s) { return 0 }
    return [int64]$s
}

function Format-Size {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# ------------------------------------------------------------
#  Safety guard: these paths and everything under them are off limits
# ------------------------------------------------------------
$Protected = @(
    (Join-Path $env:USERPROFILE 'Desktop')
    (Join-Path $env:USERPROFILE 'Documents')
    (Join-Path $env:USERPROFILE 'Downloads')
    (Join-Path $env:USERPROFILE 'Pictures')
    (Join-Path $env:USERPROFILE 'Videos')
    (Join-Path $env:USERPROFILE 'WPS Cloud Files')
    (Join-Path $env:USERPROFILE 'WPSDrive')
    (Join-Path $env:APPDATA 'kingsoft')
    'C:\Windows\Installer'
    'C:\Windows\WinSxS'
    'C:\Windows\System32'
    'C:\Program Files'
    'C:\Program Files (x86)'
    'C:\ProgramData\Microsoft\VisualStudio'
)

function Test-SafeTarget {
    param([string]$Path)
    foreach ($p in $Protected) {
        if ($Path -ieq $p) { return $false }
        if ($Path.StartsWith($p + '\', [StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    return $true
}

# ------------------------------------------------------------
#  Cleanup targets (allow-list)
# ------------------------------------------------------------
$Targets = @(
    @{ Label = 'Thunder cloud playback cache'; Path = (Join-Path $env:LOCALAPPDATA 'Temp\Thunder Network'); NeedAdmin = $false }
    @{ Label = 'Thunder live update temp';     Path = (Join-Path $env:LOCALAPPDATA 'Temp\XLLiveUD');       NeedAdmin = $false }
    @{ Label = 'Doubao updater packages';      Path = (Join-Path $env:LOCALAPPDATA 'Doubao\User Data\update'); NeedAdmin = $false }
    @{ Label = 'NVIDIA App update packages';   Path = 'C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework'; NeedAdmin = $true }
    @{ Label = 'NVIDIA driver downloads';      Path = 'C:\ProgramData\NVIDIA Corporation\Downloader'; NeedAdmin = $true }
)

if ($Deep) {
    $Targets += @{ Label = 'NVIDIA shader cache';      Path = (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache'); NeedAdmin = $false }
    $Targets += @{ Label = 'Windows Update downloads'; Path = 'C:\Windows\SoftwareDistribution\Download'; NeedAdmin = $true }
}

# ------------------------------------------------------------
#  Restore
# ------------------------------------------------------------
if ($Restore) {
    Write-Host ''
    Write-Host '========== Restore settings ==========' -ForegroundColor Cyan
    Write-Host ''

    $regs = Get-ChildItem -LiteralPath $BackupDir -Filter 'autostart_*.reg' -File -ErrorAction SilentlyContinue
    if ($regs.Count -eq 0) {
        Log 'No autostart backup found' 'Yellow'
    } else {
        foreach ($r in $regs) {
            $out = & reg import $r.FullName 2>&1
            if ($LASTEXITCODE -eq 0) { Log ('Restored autostart entry: ' + $r.Name) 'Green' }
            else { Log ('Restore failed: ' + $r.Name + ' -> ' + $out) 'Red' }
        }
    }

    $taskFile = Join-Path $BackupDir 'scheduled-tasks.json'
    if (Test-Path -LiteralPath $taskFile) {
        $recs = Get-Content -LiteralPath $taskFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($r in $recs) {
            try {
                Enable-ScheduledTask -TaskName $r.Name -TaskPath $r.Path -ErrorAction Stop | Out-Null
                Log ('Re-enabled scheduled task: ' + $r.Name) 'Green'
            } catch {
                Log ('Enable failed: ' + $r.Name + ' -> ' + $_.Exception.Message) 'Red'
            }
        }
    } else {
        Log 'No scheduled task backup found' 'Yellow'
    }

    Write-Host ''
    Log 'Restore finished. Some settings take effect after a reboot or a new sign-in.' 'Cyan'
    return
}

# ------------------------------------------------------------
#  Report only (read-only)
# ------------------------------------------------------------
if ($Report) {
    Write-Host ''
    Write-Host '========== Cache usage report ==========' -ForegroundColor Cyan
    Write-Host ''
    $total = 0
    foreach ($t in $Targets) {
        $sz = Get-DirSize $t.Path
        $total += $sz
        $flag = if (Test-Path -LiteralPath $t.Path) { '' } else { ' [not present]' }
        Write-Host ('  {0,-32} {1,12}{2}' -f $t.Label, (Format-Size $sz), $flag)
    }
    Write-Host ('  {0,-32} {1,12}' -f 'Total', (Format-Size $total)) -ForegroundColor Yellow
    Write-Host ''
    Write-Host ('  C: free space: {0:N2} GB' -f ((Get-PSDrive C).Free / 1GB))
    return
}

# ------------------------------------------------------------
#  Main flow: cleanup
# ------------------------------------------------------------
$freeBefore = (Get-PSDrive C).Free
Write-Host ''
Write-Host '========== C Drive Maintenance ==========' -ForegroundColor Cyan
Write-Host ('  Mode: ' + $(if ($DryRun) { 'dry run (nothing will be deleted)' } else { 'cleanup' }))
Write-Host ('  Administrator: ' + $(if ($IsAdmin) { 'yes' } else { 'no (some targets will be skipped)' }))
Write-Host ''

Log ('Started. C: free space ' + (Format-Size $freeBefore))
Log ('Log file: ' + $LogFile)

$results = @()

foreach ($t in $Targets) {
    $p = $t.Path
    if (-not (Test-SafeTarget $p)) {
        Log ('[skip] ' + $t.Label + ' is on the protected list: ' + $p) 'Yellow'
        continue
    }
    if (-not (Test-Path -LiteralPath $p)) {
        $results += [pscustomobject]@{ Name = $t.Label; Reclaimed = 0; Status = 'not present' }
        continue
    }
    if ($t.NeedAdmin -and -not $IsAdmin) {
        Log ('[skip] needs administrator rights: ' + $t.Label) 'Yellow'
        $results += [pscustomobject]@{ Name = $t.Label; Reclaimed = 0; Status = 'needs admin' }
        continue
    }

    $before = Get-DirSize $p
    if ($before -eq 0) {
        $results += [pscustomobject]@{ Name = $t.Label; Reclaimed = 0; Status = 'already clean' }
        continue
    }

    if ($DryRun) {
        Log ('[dry run] ' + $t.Label + ' would free ' + (Format-Size $before))
        $results += [pscustomobject]@{ Name = $t.Label; Reclaimed = $before; Status = 'dry run' }
        continue
    }

    $del = 0; $locked = 0
    Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object {
        try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop; $del++ }
        catch { $locked++ }
    }
    Get-ChildItem -LiteralPath $p -Recurse -Force -Directory -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending | ForEach-Object {
            try {
                if (-not (Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue)) {
                    Remove-Item -LiteralPath $_.FullName -Force -Recurse -ErrorAction Stop
                }
            } catch {}
        }

    $after = Get-DirSize $p
    $freed = $before - $after
    $status = if ($locked -gt 0) { "cleaned ($locked in use, skipped)" } else { 'cleaned' }
    Log ('[done] ' + $t.Label + ': freed ' + (Format-Size $freed) + ', removed ' + $del + ' files') 'Green'
    $results += [pscustomobject]@{ Name = $t.Label; Reclaimed = $freed; Status = $status }
}

# ---- Extra: leftovers from a cancelled Visual Studio install ----
$tmpRoot = Join-Path $env:LOCALAPPDATA 'Temp'
if ((Test-Path -LiteralPath $tmpRoot) -and (Test-SafeTarget $tmpRoot)) {
    $cut = (Get-Date).AddDays(-1)
    $freed = 0; $cnt = 0
    Get-ChildItem -LiteralPath $tmpRoot -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $d = $_
        if ($d.LastWriteTime -gt $cut) { return }
        $vsix = Get-ChildItem -LiteralPath $d.FullName -Recurse -Filter '*.vsix' -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $vsix) { return }
        $sz = Get-DirSize $d.FullName
        if ($sz -lt 100MB) { return }
        if ($DryRun) {
            Log ('[dry run] VS install leftover ' + $d.Name + ' would free ' + (Format-Size $sz))
            $freed += $sz; $cnt++
            return
        }
        $del = 0; $lk = 0
        Get-ChildItem -LiteralPath $d.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object {
            try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop; $del++ } catch { $lk++ }
        }
        $after = Get-DirSize $d.FullName
        $freed += ($sz - $after); $cnt++
    }
    if ($cnt -gt 0) {
        Log ('[done] VS install leftovers: ' + $cnt + ' folders, freed ' + (Format-Size $freed)) 'Green'
        $results += [pscustomobject]@{ Name = 'VS install leftovers'; Reclaimed = $freed; Status = 'cleaned' }
    }
}

# ---- Block: Thunder silent autostart (it rewrites the registry every launch) ----
function Save-RunEntryBackup {
    param([string]$Name, [string]$Value)
    $bak = Join-Path $BackupDir ('autostart_' + $Name + '.reg')
    if (Test-Path -LiteralPath $bak) { return $bak }
    $esc = $Value.Replace('\', '\\').Replace('"', '\"')
    $content = @(
        'Windows Registry Editor Version 5.00'
        ''
        '[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run]'
        ('"' + $Name + '"="' + $esc + '"')
    ) -join "`r`n"
    [IO.File]::WriteAllText($bak, $content, (New-Object Text.UnicodeEncoding))
    return $bak
}

$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
foreach ($name in @('Thunder')) {
    $v = (Get-ItemProperty -Path $runKey -Name $name -ErrorAction SilentlyContinue).$name
    if ($v) {
        if ($DryRun) {
            Log ('[dry run] would remove autostart entry: ' + $name)
        } else {
            $bak = Save-RunEntryBackup -Name $name -Value $v
            Remove-ItemProperty -Path $runKey -Name $name -ErrorAction SilentlyContinue
            $chk = (Get-ItemProperty -Path $runKey -Name $name -ErrorAction SilentlyContinue).$name
            if (-not $chk) {
                Log ('[blocked] autostart entry removed: ' + $name + ' (backup: ' + (Split-Path $bak -Leaf) + ')') 'Green'
                $results += [pscustomobject]@{ Name = 'Thunder autostart'; Reclaimed = 0; Status = 'blocked' }
            } else {
                Log ('[warning] could not remove autostart entry: ' + $name) 'Red'
            }
        }
    } else {
        Log '[ok] Thunder autostart entry not present'
    }
}

# ---- Block: NVIDIA App self-update downloads ----
$taskFile = Join-Path $BackupDir 'scheduled-tasks.json'
$tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'NVIDIA App SelfUpdate*' -and $_.State -ne 'Disabled' }
foreach ($tk in $tasks) {
    if ($DryRun) {
        Log ('[dry run] would disable scheduled task: ' + $tk.TaskName)
        continue
    }
    if (-not $IsAdmin) {
        Log ('[skip] disabling scheduled tasks requires administrator rights: ' + $tk.TaskName) 'Yellow'
        continue
    }
    $recs = @()
    if (Test-Path -LiteralPath $taskFile) {
        $recs = @(Get-Content -LiteralPath $taskFile -Raw -Encoding UTF8 | ConvertFrom-Json)
    }
    if (-not ($recs | Where-Object { $_.Name -eq $tk.TaskName })) {
        $recs += [pscustomobject]@{ Name = $tk.TaskName; Path = $tk.TaskPath; State = [string]$tk.State }
        $recs | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $taskFile -Encoding UTF8
    }
    try {
        Disable-ScheduledTask -TaskName $tk.TaskName -TaskPath $tk.TaskPath -ErrorAction Stop | Out-Null
        Log ('[blocked] scheduled task disabled: ' + $tk.TaskName) 'Green'
        $results += [pscustomobject]@{ Name = 'NVIDIA auto-update'; Reclaimed = 0; Status = 'blocked' }
    } catch {
        Log ('[warning] disable failed: ' + $tk.TaskName + ' -> ' + $_.Exception.Message) 'Red'
    }
}

# ------------------------------------------------------------
#  Summary
# ------------------------------------------------------------
$freeAfter = (Get-PSDrive C).Free
Start-Sleep -Milliseconds 300
$freeAfter = (Get-PSDrive C).Free
$delta = $freeAfter - $freeBefore

Write-Host ''
Write-Host '---------- This run ----------' -ForegroundColor Cyan
$results | ForEach-Object {
    if ($_.Reclaimed -gt 0) {
        Write-Host ('  {0,-28} freed {1,10}   {2}' -f $_.Name, (Format-Size $_.Reclaimed), $_.Status)
    } else {
        Write-Host ('  {0,-28} {1,16}   {2}' -f $_.Name, '', $_.Status)
    }
}
Write-Host ''
if ($DryRun) {
    Write-Host ('  Dry run finished. Nothing was deleted. C: free space: {0:N2} GB' -f ($freeAfter/1GB)) -ForegroundColor Yellow
    Log 'Dry run finished, nothing was deleted'
} else {
    Write-Host ('  C: free space: {0:N2} GB  ->  {1:N2} GB' -f ($freeBefore/1GB), ($freeAfter/1GB)) -ForegroundColor Yellow
    if ($delta -gt 0) {
        Write-Host ('  Freed this run: +{0:N2} GB' -f ($delta/1GB)) -ForegroundColor Yellow
        Log ('Finished. Free space gained: ' + (Format-Size $delta))
    } else {
        Write-Host '  Nothing big to clean this time (small fluctuations are normal)' -ForegroundColor DarkGray
        Log 'Finished. Nothing big to clean this time'
    }
    Log ('C: free space: ' + (Format-Size $freeAfter))
}
if (-not $IsAdmin) {
    Write-Host '  Tip: run as administrator to also clean NVIDIA update packages.' -ForegroundColor DarkGray
    Write-Host '       Right-click clean-c-drive.cmd -> Run as administrator' -ForegroundColor DarkGray
}
Write-Host ''
Write-Host '  To undo every "block" action, run restore-settings.cmd' -ForegroundColor DarkGray
Write-Host ''
