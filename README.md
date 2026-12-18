# PlanTree

**用日历安排时间，用目标树串起每天的行动。**

*Plan your year down to a single day. Follow a day's work back to the goal it serves.*

[下载 v3.0.0](https://github.com/se-treasurew/PlanTree/releases/tag/v3.0.0) · [使用手册](对外使用文档.md) · [核心产品设计](核心产品设计.md) · [自托管同步](server/README.md) · [English](#english)

**Windows x64 · Android · 本地优先 · 可选自托管同步 · [MIT](LICENSE)**

<a id="简体中文"></a>

## 今天做的事，在推进哪个目标？

PlanTree 是一款个人任务规划工具。你可以从年度目标出发，逐步安排每个月、每一周要做的事。也可以先记下今天的任务，日后再把它连到目标上。打开就能离线使用，无需注册。

假设你今年要投稿第一篇论文。周一早上，日历里有两件事。

```text
年  投稿第一篇论文
└─ 月  完成实验部分
   └─ 周  核对实验结果
      └─ 周一 09:15  复核实验数据

周一  提交报销单（独立任务）
```

日历告诉你周一上午九点一刻要做什么。沿着目标树往上看，你还能知道这次复核是为了哪篇论文。**两处是同一项任务，勾选一次就够了。** 至于报销单，记下来就可以。

### 同一项任务，两种看法

打开「目标树」，切换「按目标」和「按时间」。日历、两张树图和列表引用同一份任务。

| 想解决的问题 | 在 v3.0.0 里怎么做 |
| --- | --- |
| 复核数据属于哪个项目？ | 在「按目标」里沿连线追溯。把日任务直接挂到周、月或年任务，也可以放在跨年的长期目标下。临时任务可以独立存在。 |
| 这个月要完成哪些事？ | 在「按时间」中选择月份，打开「仅看该月」。自动布局按年、月、周、日分列。 |
| 上周五的工作去了哪里？ | 把未完成的复核任务顺延至周一。打开「历史安排」可从周五的只读记录定位到周一。原来所属的目标仍在，提醒跟随当前安排。 |
| 论文投稿了，下级还有待办怎么办？ | 完成或归档上级前查看影响范围，选择保留或批量处理下级待办。保留的待办仍能从时间视图找到。 |

日、周、月、年任务都支持逾期处理和顺延。改期、顺延和改挂会留下计划历史。升级前只有起始周期和顺延次数的任务，沿用当时实际保存的信息。[阅读设计与例子](核心产品设计.md)

### 在画布上调整计划

- **自动布局**下，在「按目标」中拖到新上级，在「按时间」中拖到目标周期。松手后核对变更，再确认。拖到画布边缘可以连续平移，移回中间便于对准落点。
- **自由布局**下，拖动卡片主体只改变本机位置。在「按目标」中可以从连接点拖线改挂。两张图分别记住位置，时间图还按月区分。
- **电脑和手机**都支持缩放、小地图、图层和多选。电脑按 `V` 框选，手机点「多选」逐项选择。批量改挂或重排前可以预览，常用画布操作支持撤销和重做。
- Windows 可将当日便笺放在桌面并驻留托盘。Android 可横屏、滑动日历切换周期，长按约 0.3 秒拖动树图卡片。两端都可以输入排期时间、确认重叠日程并为任务加色标。

## 下载与安装

从 [GitHub Releases · v3.0.0](https://github.com/se-treasurew/PlanTree/releases/tag/v3.0.0) 选择一个文件。

| 平台 | 文件名 | 安装方式 |
| --- | --- | --- |
| Windows 安装版 | `PlanTree-v3.0.0-windows-x64-setup.exe` | 推荐。按向导安装到当前用户目录，无需管理员权限 |
| Windows 便携版 | `PlanTree-v3.0.0-windows-x64-portable.zip` | 完整解压后运行 `plantree.exe`，保留同目录的 DLL 和 `data/` |
| Android 通用版 | `PlanTree-v3.0.0-android-universal.apk` | 适用于 `arm64-v8a`、`armeabi-v7a` 和 `x86_64` 设备 |

支持 64 位 Windows 10（1903 及以上）和 Windows 11。若系统提示缺少 `VCRUNTIME140.dll`，请安装 Microsoft Visual C++ Redistributable x64。

下载同一版本的 `SHA256SUMS.txt`，在下载目录中用 PowerShell 计算文件哈希，与清单里对应文件的一行核对。校验 ZIP 或 APK 时换成相应文件名。

```powershell
Get-FileHash .\PlanTree-v3.0.0-windows-x64-setup.exe -Algorithm SHA256
```

<a id="local-backup--data-safety"></a>

## 数据放在哪里？

默认使用本机 SQLite，离线工作区直接支持长期目标和计划历史。Windows 离线库通常位于 `%USERPROFILE%\Documents\plantree.sqlite`。离线库与各账号分开，切回离线即可找回本机任务。画布坐标和锁定状态只保存在本机。

### 从 v2 升级

1. **先备份。** 在设置中导出 JSON，需要同步的设备先完成同步。退出 Windows 托盘中的旧程序，或在 Android 上直接覆盖安装。首次打开时自动迁移本机库，之后请统一使用新版。新版支持在空离线库中恢复旧版和新版备份。
2. **只用普通同步的账号可以稍后升级。** 更新客户端后仍能查看两张树图、定位、新建和编辑普通任务。要同步长期目标和计划历史，请先备份并更新自托管服务，再更新该账号的所有设备。[服务端升级与回退](server/README.md#v3-upgrade)
3. **由你决定何时启用。** 在一台设备的「设置 → 双树与计划历史」点「检查双树同步」，导出备份并确认。**启用后，旧客户端将无法继续同步该账号。** 其余设备用新版加入，若有待发修改，按提示保留并核对草稿。[详细步骤](对外使用文档.md#sync-v3)

自托管服务使用 Go 和 SQLite，提供 `/admin` 管理台、邮箱验证、设备管理和数据库热备。[部署与 HTTPS](server/README.md) · [服务器备份与恢复](server/README.md#保存和恢复服务器数据库)

## 开发与部署

客户端使用 Flutter、Riverpod 和 Drift。Windows 与 Android 共享纯 Dart 业务规则，依赖方向为 `presentation → domain ← data`，平台适配放在 `core/`。任务界面读写本机数据库，同步服务按需连接。

<details>
<summary>从源码运行、测试和构建</summary>

使用 Flutter `3.50.1`、Dart `3.14.0`，依赖版本见 [pubspec.lock](pubspec.lock)。Windows 构建需 Visual Studio C++ 工具链。调试时显式指定开发环境，避免读写日常任务库。

```powershell
flutter pub get --enforce-lockfile
flutter run -d windows --dart-define=PLANTREE_ENV=dev
```

使用 `flutter devices` 查看 Android 设备 ID，替换上面的 `windows` 即可调试。修改 Drift 表后运行 `dart run build_runner build --delete-conflicting-outputs`。检查和本地构建命令如下。

```powershell
dart analyze --fatal-infos
flutter test --no-pub
flutter build windows --release --no-pub
```

同步集成测试使用独立的回环服务。安装 Go 后运行 `.\scripts\test_planning_sync.ps1 -All`。要同时验证旧协议，请用 `-LegacyServerPath` 指定本地旧版服务程序。[完整验证命令](V3.0开发计划.md#本地分级验证) · [CI 配置](.github/workflows/ci.yml)

Windows 打包使用 Inno Setup 6。Android 正式签名由本机 `android/key.properties` 或签名环境变量提供。验收及发版检查见 [工程约定](AGENTS.md)。

```powershell
.\scripts\package_release.ps1
flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=3.0.0
```

</details>

<details>
<summary>启动可选的自托管同步服务</summary>

在仓库根目录打开 PowerShell，进入服务端目录。首次启动前在 `.env` 设置 `ADMIN_PASSWORD`，保留已有配置。

```powershell
Set-Location server
if (-not (Test-Path -LiteralPath .env)) { Copy-Item -LiteralPath .env.example -Destination .env }
```

配置完成后在同一目录启动服务。

```powershell
docker compose up --build -d --wait
Invoke-RestMethod http://127.0.0.1:8080/api/v1/health
```

在本机打开 `http://127.0.0.1:8080/admin`。远程访问请参照[自托管手册](server/README.md)配置 HTTPS。服务端使用 Go `1.27.4`，在 `server/` 运行 `go vet ./...` 和 `go test -race ./...` 验证。

</details>

[核心产品设计](核心产品设计.md) · [开发进度与验收](开发计划.md) · [数据隔离与同步协议](V2.0开发计划.md) · [工程约定](AGENTS.md)

## 版本历史与开源协议

**v3.0.0**　双树视图、长期目标、计划历史、四周期顺延与逾期、归档、批量编辑和自由布局。账号可以分步启用双树同步。

<details>
<summary>查看以往版本</summary>

| 版本 | 主要变化 |
| --- | --- |
| v2.0.7 | Windows 可从目标树空白处新建四种周期的任务，并改进日视图的键盘操作。Android 支持周历和月历点选日期、年历任务分布、三档时间轴缩放，改善横屏输入与小比例树图阅读。沿用 v2.0.6 的服务端与数据库。 |
| v2.0.6 | 手动输入排期时间、重叠确认、四种周期的任务色标及跨端同步 |
| v2.0.5 | 改密恢复、并发编辑保护、同步与树图性能、服务端快照恢复和管理操作加固 |
| v2.0.4 | Android 交互时间轴、周期横滑、树图改挂、横屏与应用内更新，改进 Windows 便携版更新 |
| v2.0.3 | 可选加密记住密码、Windows 无窗更新和便笺边框修复 |
| v2.0.2 | 重新设计服务器连接、注册与登录流程 |
| v2.0.1 | 数据库迁移和更新修复、正式签名 APK、服务端配置修正 |
| v2.0.0 | Android、离线与在线切换、自托管同步、管理台、邮箱验证和冲突副本 |
| v1.0 / v1.0.1 | Windows 单机版，归档于 `release/v1` |

</details>

[全部发行记录](https://github.com/se-treasurew/PlanTree/releases) · [MIT 许可证](LICENSE)

---

## English

**PlanTree connects your calendar to your goals.** Plan on Windows, check your day on Android, or use either device on its own. Your tasks live in a local SQLite database. No account is required.

[Download v3.0.0](https://github.com/se-treasurew/PlanTree/releases/tag/v3.0.0) · [简体中文](#简体中文) · [Product design, in Chinese](核心产品设计.md)

### From a research paper to Monday morning

Suppose you plan to submit a paper this year. On Monday you have two tasks. One moves the paper forward. The other is an expense claim.

```text
Year   Submit my first paper
└─ Month   Finish the experiments section
   └─ Week   Check the results
      └─ Mon 09:15   Review the data

Mon   Submit expenses   (independent)
```

Schedule the data review on your timeline, then follow its branch in the goal tree. **Both views show the same task.** Check it off once. You decide when the paper itself is finished. The expense claim can stay independent or join a goal later.

### Two views of the same plan

- **By goal** shows how the data review contributes to the paper. Attach it directly to a larger task or a long-term goal that spans years. The expense claim can stay independent.
- **By time** shows yearly, monthly, weekly and daily tasks in four columns in automatic layout. Focus on one month to see what is scheduled. If Friday's review moves to Monday, open the read-only history on Friday to find the current task. Only its current schedule can trigger a reminder.
- **On the canvas**, drag to change a parent or period and review the change before confirming. Hold near an edge to pan. In free layout, dragging a card just moves it on this device. Use the connector in the goal view to change its parent. Press `V` on Windows or tap multi-select on Android to edit several tasks together.

All four time scales support overdue handling and deferral. Review pending subtasks when completing or archiving a parent. Keep the ones you still need on your calendar.

### Upgrading from v2

1. Export a JSON backup and sync all devices. Exit PlanTree from the Windows tray or install the Android update over your existing app. The new client migrates local data on first use. Use v3 for subsequent edits. Restore either backup format into an empty offline workspace.
2. Offline workspaces get the planning tools immediately. Existing accounts can continue to sync ordinary tasks. To sync goals and history, back up and upgrade your self-hosted server and update every device first.
3. Enable planning sync in Settings on one device after exporting the requested backup. **Older clients can no longer sync that account once enabled.** Join from each updated device and review any pending drafts. [Server upgrade guide in Chinese](server/README.md#v3-upgrade)

<a id="download--install"></a>

### Download & Install

Choose a file from [GitHub Releases · v3.0.0](https://github.com/se-treasurew/PlanTree/releases/tag/v3.0.0).

| Package | Filename | Installation |
| --- | --- | --- |
| Windows installer | `PlanTree-v3.0.0-windows-x64-setup.exe` | Recommended. Installs for the current user without admin rights |
| Windows portable | `PlanTree-v3.0.0-windows-x64-portable.zip` | Extract the entire folder and run `plantree.exe` alongside its DLLs and `data/` |
| Android universal | `PlanTree-v3.0.0-android-universal.apk` | Supports `arm64-v8a`, `armeabi-v7a` and `x86_64` |

Windows requires 64-bit Windows 10 (1903 or later) or Windows 11. Download `SHA256SUMS.txt` from the same release. Compare the PowerShell output with the matching entry, substituting the ZIP or APK filename as needed.

```powershell
Get-FileHash .\PlanTree-v3.0.0-windows-x64-setup.exe -Algorithm SHA256
```

On Windows, the default offline database is `%USERPROFILE%\Documents\plantree.sqlite`. Free-layout positions stay on the device. See the [user guide](对外使用文档.md) and [self-hosting guide](server/README.md) in Chinese.

<a id="tech-stack--architecture"></a>

### Tech Stack & Architecture

Flutter `3.50.1` and Dart `3.14.0` power both clients. Riverpod manages UI state and Drift stores tasks in SQLite. The pure Dart domain layer is shared across platforms. The optional Go `1.27.4` server uses SQLite, REST and SSE, with an embedded `/admin` console for accounts, email verification, devices and backups.

<details>
<summary>Build, test and self-host</summary>

Use a separate development profile for the Windows client.

```powershell
flutter pub get --enforce-lockfile
flutter run -d windows --dart-define=PLANTREE_ENV=dev
dart analyze --fatal-infos
flutter test --no-pub
flutter build windows --release --no-pub
```

After a Drift schema change, run `dart run build_runner build --delete-conflicting-outputs` before testing. With Go installed, run `.\scripts\test_planning_sync.ps1 -All` to test against isolated services. Supply `-LegacyServerPath` with a local legacy server executable for the older protocol tests. For Windows packaging, use `.\scripts\package_release.ps1` with Inno Setup 6. Configure Android signing before running `flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=3.0.0`.

To self-host, work in `server/`. Copy `.env.example` to `.env` on first setup and set `ADMIN_PASSWORD` before starting the container. Keep any existing configuration.

```powershell
docker compose up --build -d --wait
Invoke-RestMethod http://127.0.0.1:8080/api/v1/health
```

Open `http://127.0.0.1:8080/admin` locally. See the [server guide](server/README.md) for HTTPS, backups and the upgrade required for planning sync. Run `go vet ./...` and `go test -race ./...` from `server/` to verify server changes.

</details>

### Release History & License

**v3.0.0** introduces goal and time trees, long-term goals, plan history, deferral across all four time scales, archiving, batch editing, free layout and opt-in planning sync.

<details>
<summary>Earlier releases</summary>

| Version | Highlights |
| --- | --- |
| v2.0.7 | Task creation from the Windows tree canvas and day-view keyboard improvements. Android gains date selection, a yearly overview, three timeline zoom levels, clearer tree labels and better landscape editing. The v2.0.6 server and database remain compatible. |
| v2.0.6 | Typed scheduling, overlap confirmation and synced task colors |
| v2.0.5 | Password-change recovery, concurrent editing checks, tree performance and safer server restores |
| v2.0.4 | Android timeline, calendar swipes, tree editing, landscape and in-app updates, plus a Windows portable update fix |
| v2.0.3 | Optional encrypted password storage, silent Windows updater and desktop note fixes |
| v2.0.2 | Redesigned server connection, registration and sign-in |
| v2.0.1 | Migration and updater fixes, signed APK and server configuration fixes |
| v2.0.0 | Android, self-hosted sync, admin console, email verification and recoverable conflict copies |
| v1.0 / v1.0.1 | Local Windows editions archived on `release/v1` |

</details>

[All releases](https://github.com/se-treasurew/PlanTree/releases) · [MIT License](LICENSE)
