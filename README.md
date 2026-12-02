# C 盘一键维护

一个跑在 Windows 上的 PowerShell 小工具，用来对付**偷偷往 C 盘写缓存**的国产软件和显卡驱动更新包。双击运行，清完告诉你释放了多少空间。

> A tiny Windows PowerShell tool that cleans up cache directories that keep eating your C: drive. Double-click to run, no installation needed.

---

## 它解决什么问题

C 盘空间不是被"文件"吃掉的，是被这些东西一点点啃掉的：

- **迅雷**：云盘在线播放会把视频切片缓存写到 `Temp`，看一部电影就是几个 GB；而且它每次启动都会把自己写回开机自启
- **豆包**：客户端更新包下载完不删，删了还会重新下回来
- **NVIDIA App**：驱动和 App 更新包动辄 1 GB 以上，装完留在 `ProgramData` 里
- **Visual Studio**：取消安装后，解压出来的临时目录不会自己清理

手动找这些路径很烦，而且它们会不断长回来。这个脚本就是把这些"会长回来的垃圾"列成白名单，每次开机点一下。

## 快速开始

1. 下载整个文件夹（或 `git clone`）
2. 双击 `一键清理C盘.cmd`
3. 看窗口里的结果，按任意键关闭

不需要安装任何东西。不需要管理员权限也能跑（但会少清两项，见下）。

想放桌面：右键 `一键清理C盘.cmd` → 发送到 → 桌面快捷方式。

## 三种运行方式

| 文件 | 作用 | 需要管理员 |
|---|---|---|
| `一键清理C盘.cmd` | 日常清理 + 移除迅雷自启项 | 否 |
| `一键清理C盘(管理员).cmd` | 额外清 NVIDIA 更新包、禁用 NVIDIA 自动更新任务 | 是（会弹 UAC） |
| `还原设置.cmd` | 撤销所有"阻止"动作 | 否 |

### 普通模式清理什么

| 目标 | 路径 |
|---|---|
| 迅雷云盘播放缓存 | `%LOCALAPPDATA%\Temp\Thunder Network` |
| 迅雷直播更新临时 | `%LOCALAPPDATA%\Temp\XLLiveUD` |
| 豆包更新包 | `%LOCALAPPDATA%\Doubao\User Data\update` |

外加：`%LOCALAPPDATA%\Temp` 下超过 1 天、内部含 `.vsix`、体积大于 100 MB 的目录（Visual Studio 取消安装的残留）。

### 管理员模式多清什么

| 目标 | 路径 |
|---|---|
| NVIDIA App 更新包 | `C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework` |
| NVIDIA 驱动下载 | `C:\ProgramData\NVIDIA Corporation\Downloader` |

并且会禁用计划任务 `NVIDIA App SelfUpdate_*`，让它不再自动下载安装包。

## 安全边界

这个脚本会删文件，所以边界写得很死：

**硬编码护栏**——目标路径只要落进下面这些目录（含子目录），直接跳过：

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

**只删白名单目录**——不扫描全盘、不按大小乱删、不碰注册表以外的系统设置。

**占用的文件跳过**——正在被程序使用的文件删不掉，脚本记一笔然后继续，不强杀进程。

**删除不进回收站**——所以别把 `$Targets` 改成你自己的重要目录。清的都是软件能自动重建的缓存。

## 可逆性

所有"阻止"动作都会先备份，再动手：

| 动作 | 备份位置 |
|---|---|
| 移除开机自启项 | `备份\自启_<名称>.reg` |
| 禁用计划任务 | `备份\计划任务状态.json` |

双击 `还原设置.cmd`，输入 `Y` 就会：

1. `reg import` 所有自启项备份
2. 按 JSON 记录重新 `Enable-ScheduledTask`

**不会**把已经清掉的缓存找回来——那些本来就是可重建的。

想彻底卸载：直接删掉整个文件夹。脚本没有往系统里写任何东西，除了上面那些（可还原的）注册表和计划任务。

## 日志

每次运行在 `日志\运行_<时间戳>_<模式>.log` 留一份完整记录，包含每个目标的释放量和被跳过的文件数。这些日志不会提交到仓库（见 `.gitignore`）。

## 自定义

打开 `maintenance.ps1`，改 `$Targets` 数组就能加自己的目标：

```powershell
@{ Label = '显示名称'; Path = '要清的目录'; NeedAdmin = $false }
```

加进去之前确认两件事：那个目录**只放缓存**，以及它**不在 `$Protected` 里**。

其他参数：

```powershell
.\maintenance.ps1 -Report    # 只报告占用，不删任何东西
.\maintenance.ps1 -DryRun    # 预演，告诉你将释放多少
.\maintenance.ps1 -Deep      # 额外清 NVIDIA 着色器缓存和 Windows 更新下载
.\maintenance.ps1 -Restore   # 还原
```

## 环境要求

- Windows 10 / 11
- Windows PowerShell 5.1（系统自带，无需安装 PowerShell 7）
- 脚本文件必须保存为 **UTF-8 with BOM**，否则 PowerShell 5.1 读中文会乱码

## 免责声明

这脚本按"原样"提供。清缓存本身是安全操作，但**如果你修改了 `$Targets` 指向别处，后果自负**。建议第一次运行前先用 `-DryRun` 看一眼会删什么。

## License

MIT
