# PlanTree

**用日历安排时间，用目标树串起每天的行动。**

*Plan your year down to a single day. Follow a day's work back to the goal it serves.*

[下载 v2.0.7](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7) · [使用手册](对外使用文档.md) · [核心产品设计](核心产品设计.md) · [自托管同步](server/README.md) · [English](#english)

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

### 在 v2.0.7 里试一遍

1. **从大到小拆解。** 在年视图写下「投稿第一篇论文」，再给本月安排「完成实验部分」。也可以从今天开始，直接把日任务挂到年目标下，跳过中间层级。
2. **给今天留出时间。** 把任务拖入时间轴，或输入 `915` 表示 `09:15`。如果和会议重叠，可以调整时间，也可以确认保留两项安排。
3. **计划有变时，保留来路。** 将未完成的日任务顺延到另一天，原来的父任务仍然保留。日视图的「近期逾期」先显示最近三天，需要时再展开更早的任务。
4. **回到目标树复盘。** 复核完一批数据，论文可能还差最后一张图。是否完成上级目标，由你决定。

### 电脑上规划，手机上执行

| | Windows | Android |
| --- | --- | --- |
| 看计划 | 在可调宽的三栏里并排查看上级目标、当天清单和时间轴 | 横滑翻日、周、月、年，点选日期查看当天任务 |
| 整理目标 | 右键单击树形图空白处新建任务，拖动节点改挂，右键拖动画布 | 双指缩放，长按节点改挂，可分别切换屏幕方向和树图布局 |
| 提醒自己 | 把当日便笺放在桌面，切换清单、时间轴或双栏，支持托盘驻留和自启 | 缩放日时间轴，长按任务打开操作面板，按系统权限接收本地提醒 |

两端都提供树形图和列表，可跨周期关联任务，用六种色标区分重点。日、周、月、年视图可以分别隐藏，至少保留一种。隐藏视图会保留任务、关系和提醒。[查看完整操作与快捷键](对外使用文档.md)

### 上周没做完的事，后来去了哪里？

假如周五没等到实验数据，周一才把复核任务顺延到当天。回顾上周时，你希望看到原来的计划。打开本周日历时，你希望找到接下来要做的事。回到论文目标下，你只想看到一项任务。

**这是 PlanTree 正在解决的下一个问题。** 下表区分了可以下载的版本、开发中的改动和已经确定的产品方向。

| 状态 | 范围 |
| --- | --- |
| [正式版 v2.0.7](#下载与安装) | 四种周期的日历、跨级目标树、日任务逾期处理与顺延。顺延保留首次周期、当前周期和次数 |
| 本地已验收，未发布 | 补齐周、月、年顺延与逾期操作。目标树可筛选「本期顺延」「仅逾期」，顺延后可选择改挂 |
| [已确认的设计方向](核心产品设计.md)，尚未发布 | 可选的跨年「长期目标」，可切换的目标树与时间树，保留原周期历史节点，默认自动布局并提供专业画布模式 |

未来在日历和时间树里，周五将留下一条「曾逾期，已顺延至周一」的记录。目标树默认只显示当前任务。旧记录能带你找到后续结果，不会再次提醒或重复计算完成量。[阅读这个例子的完整推演与设计取舍 →](核心产品设计.md)

## 下载与安装

从 [GitHub Releases · v2.0.7](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7) 选择一个文件。

| 平台 | 文件名 | 安装方式 |
| --- | --- | --- |
| Windows 安装版 | `PlanTree-v2.0.7-windows-x64-setup.exe` | 推荐。按向导安装到当前用户目录，无需管理员权限 |
| Windows 便携版 | `PlanTree-v2.0.7-windows-x64-portable.zip` | 完整解压后运行 `plantree.exe`，保留同目录的 DLL 和 `data/` |
| Android 通用版 | `PlanTree-v2.0.7-android-universal.apk` | 适用于 `arm64-v8a`、`armeabi-v7a` 和 `x86_64` 设备 |

支持 64 位 Windows 10（1903 及以上）和 Windows 11。若系统提示缺少 `VCRUNTIME140.dll`，请安装 Microsoft Visual C++ Redistributable x64。

下载同一版本的 `SHA256SUMS.txt`，在下载目录中用 PowerShell 计算文件哈希，与清单里对应文件的一行核对。校验 ZIP 或 APK 时换成相应文件名。

```powershell
Get-FileHash .\PlanTree-v2.0.7-windows-x64-setup.exe -Algorithm SHA256
```

<a id="local-backup--data-safety"></a>

## 数据放在哪里？

- **只用一台设备**。任务默认保存在本机 SQLite。可导出 JSON，在空离线库中恢复。Windows 离线库通常位于 `%USERPROFILE%\Documents\plantree.sqlite`，便笺、布局与同步配置位于 `%APPDATA%\PlanTree\`。
- **电脑与手机一起用**。在「设置 → 账号与同步」连接自己的服务器，选择合并本机离线任务或只使用账号数据。离线库和各账号分库存放，切回离线仍能访问原来的任务。
- **两端同时编辑**。不同字段可以自动合并。同时改了标题或备注时，可在冲突记录里查看和恢复另一份文本。登录凭据使用系统安全存储。
- **自己托管**。Go 和 SQLite 可通过 Docker Compose 部署。内置 `/admin` 管理台，支持用户与设备管理、邮箱验证和数据库热备。在线色标需要服务端支持。[部署与 HTTPS](server/README.md) · [升级色标支持](server/README.md#升级至-v206-使用任务色标) · [服务器备份与恢复](server/README.md#保存和恢复服务器数据库)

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

同步联调使用独立测试服务。`PLANTREE_TEST_SERVER` 指向当前测试实例，`PLANTREE_TEST_LEGACY_SERVER` 指向 v2.0.5 测试实例。参见 [CI 配置](.github/workflows/ci.yml) 和 [V2 开发计划](V2.0开发计划.md)。

Windows 打包使用 Inno Setup 6。Android 正式签名由本机 `android/key.properties` 或签名环境变量提供。验收及发版检查见 [工程约定](AGENTS.md)。

```powershell
.\scripts\package_release.ps1
flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=2.0.7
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

**v2.0.7**　Windows 可从目标树空白处新建四种周期的任务，并改进日视图的键盘操作。Android 支持周历和月历点选日期、年历任务分布、三档时间轴缩放，改善横屏输入与小比例树图阅读。沿用 v2.0.6 的服务端与数据库。

<details>
<summary>查看以往版本</summary>

| 版本 | 主要变化 |
| --- | --- |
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

[Download v2.0.7](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7) · [简体中文](#简体中文) · [Product design, in Chinese](核心产品设计.md)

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

### What you can do in v2.0.7

- **Plan at four scales.** Work by day, week, month or year. Link a daily task directly to a yearly goal, even across calendar periods. Switch between a tree and a list.
- **Make room for changes.** Type `915` for `09:15` or drag a task onto the timeline. When times overlap, adjust the schedule or keep both. Defer a daily task and keep its parent, original period and deferral count.
- **On Windows**, resize the three day-view panes, pin a daily note to your desktop, right-click empty canvas space to create a task, or drag a card to a new parent.
- **On Android**, swipe between periods, tap dates for their agendas, zoom the timeline and use long-press actions in the goal tree. Rotate the screen and change the tree direction independently.
- **Keep your data local or sync it.** Export JSON and restore it into an empty offline library. For multiple devices, connect a self-hosted server. Offline and account data stay separate. Edits to different fields can merge, and conflicting titles or notes have recoverable copies.

### Where did last Friday's task go?

If you moved Friday's review to Monday, you may want to see the missed plan when looking back at Friday, the work on Monday's schedule and a single task under the paper.

**Locally tested and accepted, pending release.** The development build extends deferral and overdue handling to weeks, months and years. You can filter for overdue tasks or those deferred into the selected period, then choose a new parent after deferral. These changes are outside v2.0.7.

**Product direction** — switch between a goal tree and a time tree. The calendar and time tree will keep a historical entry in the original period. The goal tree will show one current task by default. Optional long-term goals will span years. Automatic layout will remain the default, with a professional canvas for detailed planning. These features are planned.

<a id="download--install"></a>

### Download & Install

Choose a file from [GitHub Releases · v2.0.7](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7).

| Package | Filename | Installation |
| --- | --- | --- |
| Windows installer | `PlanTree-v2.0.7-windows-x64-setup.exe` | Recommended. Installs for the current user without admin rights |
| Windows portable | `PlanTree-v2.0.7-windows-x64-portable.zip` | Extract the entire folder and run `plantree.exe` alongside its DLLs and `data/` |
| Android universal | `PlanTree-v2.0.7-android-universal.apk` | Supports `arm64-v8a`, `armeabi-v7a` and `x86_64` |

Windows requires 64-bit Windows 10 (1903 or later) or Windows 11. Download `SHA256SUMS.txt` from the same release. Compare the PowerShell output with the matching entry, substituting the ZIP or APK filename as needed.

```powershell
Get-FileHash .\PlanTree-v2.0.7-windows-x64-setup.exe -Algorithm SHA256
```

On Windows, the default offline database is `%USERPROFILE%\Documents\plantree.sqlite`. Layout, desktop note and sync preferences live under `%APPDATA%\PlanTree\`. See the [user guide](对外使用文档.md) and [self-hosting guide](server/README.md) in Chinese.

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

After a Drift schema change, run `dart run build_runner build --delete-conflicting-outputs` before testing. Integration tests use disposable servers set through `PLANTREE_TEST_SERVER` and `PLANTREE_TEST_LEGACY_SERVER`. For Windows packaging, use `.\scripts\package_release.ps1` with Inno Setup 6. Configure Android signing before running `flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=2.0.7`.

To self-host, work in `server/`. Copy `.env.example` to `.env` on first setup and set `ADMIN_PASSWORD` before starting the container. Keep any existing configuration.

```powershell
docker compose up --build -d --wait
Invoke-RestMethod http://127.0.0.1:8080/api/v1/health
```

Open `http://127.0.0.1:8080/admin` locally. See the [server guide](server/README.md) for HTTPS, backups and the upgrade required for synced task colors. Run `go vet ./...` and `go test -race ./...` from `server/` to verify server changes.

</details>

### Release History & License

**v2.0.7** adds task creation from the Windows tree canvas and day-view keyboard improvements. Android gains date selection, a yearly overview, three timeline zoom levels, clearer tree labels and better landscape editing. The v2.0.6 server and database remain compatible.

<details>
<summary>Earlier releases</summary>

| Version | Highlights |
| --- | --- |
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
