param(
    [switch]$DryRun,
    [switch]$Restore,
    [switch]$Deep,
    [switch]$Report
)

$ErrorActionPreference = 'Continue'

# ============================================================
#  一键维护 C 盘
#  设计原则：只清理白名单内的缓存目录；绝不触碰工作文件；
#            被占用的文件跳过；所有"阻止"动作都先备份，可一键还原。
# ============================================================

$Root      = $PSScriptRoot
$BackupDir = Join-Path $Root '备份'
$LogDir    = Join-Path $Root '日志'
foreach ($d in @($Root, $BackupDir, $LogDir)) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

$Stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$LogFile = Join-Path $LogDir ("运行_{0}_{1}.log" -f $Stamp, $(if ($Restore) { '还原' } elseif ($Report) { '报告' } elseif ($DryRun) { '预演' } else { '清理' }))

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
#  安全护栏：这些路径及子目录永远不碰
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
#  清理目标（白名单）
# ------------------------------------------------------------
$Targets = @(
    @{ Label = '迅雷云盘播放缓存'; Path = (Join-Path $env:LOCALAPPDATA 'Temp\Thunder Network'); NeedAdmin = $false }
    @{ Label = '迅雷直播更新临时'; Path = (Join-Path $env:LOCALAPPDATA 'Temp\XLLiveUD');       NeedAdmin = $false }
    @{ Label = '豆包更新包';       Path = (Join-Path $env:LOCALAPPDATA 'Doubao\User Data\update'); NeedAdmin = $false }
    @{ Label = 'NVIDIA 更新包';    Path = 'C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework'; NeedAdmin = $true }
    @{ Label = 'NVIDIA 驱动下载';  Path = 'C:\ProgramData\NVIDIA Corporation\Downloader'; NeedAdmin = $true }
)

if ($Deep) {
    $Targets += @{ Label = 'NVIDIA 着色器缓存'; Path = (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache'); NeedAdmin = $false }
    $Targets += @{ Label = 'Windows 更新下载';  Path = 'C:\Windows\SoftwareDistribution\Download'; NeedAdmin = $true }
}

# ------------------------------------------------------------
#  还原逻辑
# ------------------------------------------------------------
if ($Restore) {
    Write-Host ''
    Write-Host '========== 还原设置 ==========' -ForegroundColor Cyan
    Write-Host ''

    $regs = Get-ChildItem -LiteralPath $BackupDir -Filter '自启_*.reg' -File -ErrorAction SilentlyContinue
    if ($regs.Count -eq 0) {
        Log '没有找到自启项备份' 'Yellow'
    } else {
        foreach ($r in $regs) {
            $out = & reg import $r.FullName 2>&1
            if ($LASTEXITCODE -eq 0) { Log ('已恢复自启项: ' + $r.Name) 'Green' }
            else { Log ('恢复失败: ' + $r.Name + ' -> ' + $out) 'Red' }
        }
    }

    $taskFile = Join-Path $BackupDir '计划任务状态.json'
    if (Test-Path -LiteralPath $taskFile) {
        $recs = Get-Content -LiteralPath $taskFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($r in $recs) {
            try {
                Enable-ScheduledTask -TaskName $r.Name -TaskPath $r.Path -ErrorAction Stop | Out-Null
                Log ('已重新启用计划任务: ' + $r.Name) 'Green'
            } catch {
                Log ('启用失败: ' + $r.Name + ' -> ' + $_.Exception.Message) 'Red'
            }
        }
    } else {
        Log '没有找到计划任务备份' 'Yellow'
    }

    Write-Host ''
    Log '还原完成。部分设置需重启或重新登录后生效。' 'Cyan'
    return
}

# ------------------------------------------------------------
#  只读报告
# ------------------------------------------------------------
if ($Report) {
    Write-Host ''
    Write-Host '========== 缓存占用报告 ==========' -ForegroundColor Cyan
    Write-Host ''
    $total = 0
    foreach ($t in $Targets) {
        $sz = Get-DirSize $t.Path
        $total += $sz
        $flag = if (Test-Path -LiteralPath $t.Path) { '' } else { ' [不存在]' }
        Write-Host ('  {0,-20} {1,12}{2}' -f $t.Label, (Format-Size $sz), $flag)
    }
    Write-Host ('  {0,-20} {1,12}' -f '合计', (Format-Size $total)) -ForegroundColor Yellow
    Write-Host ''
    Write-Host ('  C 盘可用: {0:N2} GB' -f ((Get-PSDrive C).Free / 1GB))
    return
}

# ------------------------------------------------------------
#  主流程：清理
# ------------------------------------------------------------
$freeBefore = (Get-PSDrive C).Free
Write-Host ''
Write-Host '========== 一键维护 C 盘 ==========' -ForegroundColor Cyan
Write-Host ('  模式: ' + $(if ($DryRun) { '预演（不实际删除）' } else { '实际清理' }))
Write-Host ('  管理员权限: ' + $(if ($IsAdmin) { '是' } else { '否（部分目标将跳过）' }))
Write-Host ''

Log ('开始运行，C 盘可用 ' + (Format-Size $freeBefore))
Log ('日志文件: ' + $LogFile)

$results = @()

foreach ($t in $Targets) {
    $p = $t.Path
    if (-not (Test-SafeTarget $p)) {
        Log ('[跳过] ' + $t.Label + ' 命中保护名单: ' + $p) 'Yellow'
        continue
    }
    if (-not (Test-Path -LiteralPath $p)) {
        $results += [pscustomobject]@{ 项目 = $t.Label; 释放 = 0; 状态 = '无此目录' }
        continue
    }
    if ($t.NeedAdmin -and -not $IsAdmin) {
        Log ('[跳过] ' + $t.Label + ' 需要管理员权限') 'Yellow'
        $results += [pscustomobject]@{ 项目 = $t.Label; 释放 = 0; 状态 = '需管理员' }
        continue
    }

    $before = Get-DirSize $p
    if ($before -eq 0) {
        $results += [pscustomobject]@{ 项目 = $t.Label; 释放 = 0; 状态 = '已经干净' }
        continue
    }

    if ($DryRun) {
        Log ('[预演] ' + $t.Label + ' 可释放 ' + (Format-Size $before))
        $results += [pscustomobject]@{ 项目 = $t.Label; 释放 = $before; 状态 = '预演' }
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
    $status = if ($locked -gt 0) { "已清理(跳过 $locked 个占用)" } else { '已清理' }
    Log ('[完成] ' + $t.Label + ' 释放 ' + (Format-Size $freed) + '，删除 ' + $del + ' 个文件') 'Green'
    $results += [pscustomobject]@{ 项目 = $t.Label; 释放 = $freed; 状态 = $status }
}

# ---- 附带：Visual Studio 取消下载后的解压残留 ----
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
            Log ('[预演] VS 安装残留 ' + $d.Name + ' 可释放 ' + (Format-Size $sz))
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
        Log ('[完成] VS 安装残留清理 ' + $cnt + ' 个目录，释放 ' + (Format-Size $freed)) 'Green'
        $results += [pscustomobject]@{ 项目 = 'VS 安装残留'; 释放 = $freed; 状态 = '已清理' }
    }
}

# ---- 阻止：迅雷静默自启（它启动后会自己写回注册表，所以每次都要查） ----
function Save-RunEntryBackup {
    param([string]$Name, [string]$Value)
    $bak = Join-Path $BackupDir ('自启_' + $Name + '.reg')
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
            Log ('[预演] 将移除自启项: ' + $name)
        } else {
            $bak = Save-RunEntryBackup -Name $name -Value $v
            Remove-ItemProperty -Path $runKey -Name $name -ErrorAction SilentlyContinue
            $chk = (Get-ItemProperty -Path $runKey -Name $name -ErrorAction SilentlyContinue).$name
            if (-not $chk) {
                Log ('[阻止] 已移除自启项: ' + $name + '（备份: ' + (Split-Path $bak -Leaf) + '）') 'Green'
                $results += [pscustomobject]@{ 项目 = '阻止迅雷自启'; 释放 = 0; 状态 = '已阻止' }
            } else {
                Log ('[警告] 自启项移除失败: ' + $name) 'Red'
            }
        }
    } else {
        Log ('[正常] 迅雷自启项不存在')
    }
}

# ---- 阻止：NVIDIA App 自动更新下载 ----
$taskFile = Join-Path $BackupDir '计划任务状态.json'
$tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like 'NVIDIA App SelfUpdate*' -and $_.State -ne 'Disabled' }
foreach ($tk in $tasks) {
    if ($DryRun) {
        Log ('[预演] 将禁用计划任务: ' + $tk.TaskName)
        continue
    }
    if (-not $IsAdmin) {
        Log ('[跳过] 禁用计划任务需要管理员权限: ' + $tk.TaskName) 'Yellow'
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
        Log ('[阻止] 已禁用计划任务: ' + $tk.TaskName) 'Green'
        $results += [pscustomobject]@{ 项目 = '阻止NVIDIA自动更新'; 释放 = 0; 状态 = '已禁用' }
    } catch {
        Log ('[警告] 禁用失败: ' + $tk.TaskName + ' -> ' + $_.Exception.Message) 'Red'
    }
}

# ------------------------------------------------------------
#  汇总
# ------------------------------------------------------------
$freeAfter = (Get-PSDrive C).Free
Start-Sleep -Milliseconds 300
$freeAfter = (Get-PSDrive C).Free
$delta = $freeAfter - $freeBefore

Write-Host ''
Write-Host '---------- 本次结果 ----------' -ForegroundColor Cyan
$results | ForEach-Object {
    if ($_.释放 -gt 0) {
        Write-Host ('  {0,-22} 释放 {1,10}   {2}' -f $_.项目, (Format-Size $_.释放), $_.状态)
    } else {
        Write-Host ('  {0,-22} {1,17}   {2}' -f $_.项目, '', $_.状态)
    }
}
Write-Host ''
if ($DryRun) {
    Write-Host ('  预演完成，未实际删除。当前 C 盘可用: {0:N2} GB' -f ($freeAfter/1GB)) -ForegroundColor Yellow
    Log '预演结束，未实际删除任何文件'
} else {
    Write-Host ('  C 盘可用: {0:N2} GB  ->  {1:N2} GB' -f ($freeBefore/1GB), ($freeAfter/1GB)) -ForegroundColor Yellow
    if ($delta -gt 0) {
        Write-Host ('  本次释放: +{0:N2} GB' -f ($delta/1GB)) -ForegroundColor Yellow
    } else {
        Write-Host '  本次没有需要清理的大文件（系统自身占用有小幅波动）' -ForegroundColor DarkGray
    }
    if ($delta -gt 0) {
        Log ('结束。本次实际增加可用空间 ' + (Format-Size $delta))
    } else {
        Log '结束。本次没有需要清理的大文件'
    }
    Log ('C 盘可用: ' + (Format-Size $freeAfter))
}
if (-not $IsAdmin) {
    Write-Host '  提示：以管理员身份运行可多清理 NVIDIA 更新包等系统级缓存。' -ForegroundColor DarkGray
    Write-Host '        右键「一键清理C盘」-> 以管理员身份运行' -ForegroundColor DarkGray
}
Write-Host ''
Write-Host '  如需撤销所有"阻止"动作，运行「还原设置.cmd」' -ForegroundColor DarkGray
Write-Host ''
