<div align="center">

# PlanTree

**本地优先的多时间尺度日历与任务规划软件（Windows & Android + 自托管多端同步）**  
*A Local-First Multi-Scale Calendar & Task Planner for Windows & Android with Self-Hosted Sync*

[![Platforms](https://img.shields.io/badge/Platforms-Windows%20x64%20%7C%20Android-0078D6?style=flat-square)](#download--install)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B?style=flat-square)](#tech-stack--architecture)
[![Server](https://img.shields.io/badge/Sync%20Server-Go%201.27.4%20%2B%20SQLite-00ADD8?style=flat-square)](server/README.md)
[![Storage](https://img.shields.io/badge/Storage-Local--First%20SQLite-003B57?style=flat-square)](#local-backup--data-safety)
[![License: MIT](https://img.shields.io/badge/License-MIT-4F46E5?style=flat-square)](LICENSE)

[**简体中文**](#简体中文) · [**English**](#english) · [**下载安装 / Releases**](https://github.com/se-treasurew/PlanTree/releases) · [**完整使用手册**](对外使用文档.md) · [**自托管服务端文档**](server/README.md)

</div>

---

<a id="简体中文"></a>

## 简体中文

### 项目简介

**PlanTree** 是一款**本地优先（Local-First）**的多时间尺度日历与任务规划软件，提供 **Windows 10/11 桌面端**、**Android 移动端**以及**开源单容器 Go + SQLite 自托管同步服务**，采用克制锐利的 **Linear Crisp Light** 设计语言。它用 **日 / 周 / 月 / 年** 四层日历视图组织不同颗粒度的目标，通过 **跨级关联复盘树** 将日常执行归因到中长期目标，并提供可选的 **日时间轴**、**独立桌面当日便笺**、**离线/在线双模式切换**、**内置 Web 管理台（`/admin`）** 与 **本地后台提醒**。

- **离线优先，按需在线同步**：默认以离线模式运行，无需账号即可使用全部核心功能（数据保存在本机 SQLite 并支持 JSON 备份恢复）；输入自托管服务器地址后可一键切入在线模式，支持将离线任务合并上传并实现 Windows 与 Android 秒级双向同步。
- **字段级并发合并，绝不静默丢字**：同步引擎按 8 个独立字段组做逻辑时钟合并，双端改不同字段自动无损收敛，双端同时改同一标题/备注时自动保留败出文本副本供随时对比或恢复。
- **反机械进度回算**：跨级关联遵循严格偏序森林（`父粒度 > 子粒度`，天然无环），仅用于目标归因与复盘，绝不自动篡改父任务状态或展示虚假百分比进度条。
- **Windows 与 Android** 都能查看四层日历、安排日程和管理目标树。Windows 提供三栏工作区、快捷键和独立桌面便笺。Android 支持横滑切换周期、月历点选、时间轴缩放和长按任务操作。

<!-- 后续可在仓库添加界面截图并取消下方注释：
![PlanTree Day View](docs/screenshots/day-view.png)
![PlanTree Target Tree](docs/screenshots/target-tree.png)
-->

---

### 核心功能

#### 1. 四层时间尺度日历与独立开关
- **日 / 周 / 月 / 年独立开关**：可在设置中自由显隐任意时间尺度视图（强制至少保留 1 个开启），启动时自动进入最细粒度的已开启视图；隐藏视图不删除数据与提醒。
- **逐级下钻与兜底明细**：统一遵循 `年 → 月 → 周 → 日` 逐级下钻并自动跳过隐藏视图；若更细视图均关闭，则打开对应周期明细面板。
- **跨月周视觉提示与双态当期导航**：跨月 ISO 周在周视图新月份 `1` 日列头标注月份胶囊与清晰分界线，全应用所有周次标签悬停提示精确周一至周日起止日期；顶部导航栏以固定宽度双态控件区分「当期状态徽标」与「`↩ 今天/本周/本月/今年` 返回按钮」，避免翻页错觉与位置抖动。

#### 2. 日视图自由三栏与可选时间轴
- **手动拖拽三栏分屏**：左栏（上层参考栏）、中栏（任务清单与近期逾期）、右栏（`00:00–24:00` 时间轴）之间均可直接拖动细线调宽、双击复位，布局自动持久化至本机。
- **上层参考与渐进逾期**：左栏「周 / 月 / 年」参考分节支持独立折叠，可将日任务直接拖至上层任务建立关联；底部默认折叠的「近期逾期」默认展示最近 3 天并支持每次按 7 天窗口渐进展开，跨零点绝不自动篡改原始日期。
- **高效时间轴排期**：支持无时间任务拖入（15 分钟吸附、默认 30 分钟）、空白处单击新建（30 分钟）或垂直框选精确时段、上下边 15 分钟步进缩放、重叠任务并排分列、拖回取消排期；支持 **`20%–250%` 光标锚定滚轮缩放**、右键拖动平移、可配置 **`0%–100%` 低缩放防误拖阈值**、拖拽防误触与 4 秒「撤销」恢复。
- **手动排期与重叠确认**。Windows 和 Android 可直接输入 `09:15` 或 `915`。主动安排任务遇到同日重叠时，可返回调整或确认保存两项任务。
- **任务色标**。日、周、月、年任务都可以选用六种预设颜色或清除色标。颜色可随任务跨设备同步，复制任务与 JSON 备份都会保留颜色。

#### 3. 跨级关联复盘树与目标树总览
- **树形图 / 列表双视图**：支持横向树 / 纵向树切换、单击父节点折叠/展开子树、全局筛选（全部 / 仅待办 / 仅关联树）及右侧滑出「关联复盘树」抽屉。
- **空白处右键新建**　在 Windows 的「目标树 → 树形图」中，右键单击空白处即可新建年、月、周、日任务。周期跟随日历中选中的日期，可在保存前更改。
- **思维导图式拖拽改父节点**：按住任意日 / 周 / 月节点卡片拖向更粗粒度父节点即可实时重挂（合法目标高亮 + 靛蓝预览连线 + `松开挂载` / `松开 · 跨周期` 提示 + 松手自动展开折叠目标 + 4 秒撤销），拖至顶部放置区可一键解绑为独立根节点。
- **超大树视野操控**：与时间轴统一支持**右键随时拖动画布**（任意位置起拖 `> 4px` 平移，原地右键照常弹出菜单）、左键拖节点近四边 **60fps 自动滚屏**、拖拽中按住右键同步拖画布以及滚轮缩放至最低 `25%`。
- **安全删除父任务**：删除含子任务的父节点前明确提示受影响直接子任务数，确认后在单事务中解除直接子节点挂载再软删除父节点，绝不级联破坏子树。

#### 4. 独立进程桌面当日便笺
- 以独立子进程运行（与主进程通过 Win32 Job Object 绑定生命周期与 `WM_COPYDATA` 实时同步，彻底隔离渲染上下文且主进程退出零残留），不占任务栏与 `Alt+Tab`。
- 支持 **清单 / 时间轴 / 双栏** 三态视图（点「双栏」沿就近屏幕边缘向内平滑展开）、日期左右翻页与一键回今日、始终置顶、锁定防误触、透明度切换及位置/宽度记忆。

#### 5. 离线 / 在线双模式、自托管同步与管理后台（V2.0 新增）
- **无缝双模式切换**：桌面左导航栏底部实时展示「离线 / 在线 / 同步异常与冲突红点」状态；首次切入在线模式可一键「合并上传本机离线任务」（先自动留存本地备份）或「仅使用服务器账号数据」，退出切回离线时原离线库与账号缓存均完好保留。
- **多端实时同步与冲突保护**：SQLite 触发器自动捕获业务变更（排除本机提醒状态），支持防抖幂等 Push、单调游标 Pull、SSE 实时推送、`sync_epoch` 服务端回滚保护、父删同事务解绑子任务及「查看冲突」一键复制/恢复文本副本。
- **标准 SMTP 邮箱账号与密码安全**：支持邮箱验证码注册、**用户名或邮箱 + 密码登录**（已有老账号无邮箱完全兼容并可随时绑定邮箱）、忘记密码邮箱重置、**修改密码后全部在线设备强制退出重登**；全部密码输入框支持眼睛图标显隐切换，Refresh Token 存入系统安全凭据库并具备重放检测吊销保护。
- **内置服务端 Web 管理后台（`/admin`）**：编译入单一 Go 二进制与 ~20MB Docker 镜像（零外部 CDN），提供服务总览、用户管理（新建/重置密码/禁用启用/查看并踢下线单台设备）、实时配置注册策略与标准 SMTP（AES-256-GCM 加密存储 + 一键发送测试邮件）、SQLite `VACUUM INTO` 热备下载、反向代理 `TRUSTED_PROXY_CIDRS` 真实 IP 限流与定时过期清理。
- **Android 移动端**：完整触屏四尺度视图与目标树，支持与桌面端实时跨端同步、基于系统 `AlarmManager` 的锁屏/重启/时区变化本地提醒，以及原生 SAF 文件选择器 JSON 备份与恢复。

#### 6. Windows 桌面生命周期、后台提醒与安全更新
- **单实例保护与托盘驻留**：Win32 命名互斥锁防止重复多开（同时支持 `--dev-instance=<名称>` 按需隔离多开）；关闭窗口支持「每次询问 / 最小化到托盘 / 直接退出」三种可配置策略。
- **零闪窗开机自启**：开启后注册带 `--minimized` 参数的登录自启项，开机直接静默驻留托盘、无白窗闪烁、不抢占焦点。
- **跨午夜后台系统通知**：每 30 秒串行扫描到期已排期日任务，支持跨午夜提前提醒、启动/休眠恢复补发、去重防重发及改期（含远端同步改期）自动重置。
- **版本化 JSON 备份与一键安全更新**：原生文件对话框导出/空库恢复版本化 JSON；支持可选只读检查 GitHub Releases 新版本，强制校验 `SHA256SUMS.txt` 后一键覆盖升级重启。

---

### 下载与安装

在 [GitHub Releases](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7) 下载 `v2.0.7`，根据设备选择下方文件。

| 发行形态 | 文件名示例 | 适用人群与特点 |
| :--- | :--- | :--- |
| **Windows 安装版（推荐）** | `PlanTree-v2.0.7-windows-x64-setup.exe` | 单文件 Inno Setup 中文/英文向导，默认安装至当前用户目录（**无需管理员权限**），自动创建开始菜单与桌面快捷方式，覆盖升级不丢失本地数据 |
| **Windows 绿色便携版** | `PlanTree-v2.0.7-windows-x64-portable.zip` | 免安装，完整解压至固定目录（如 `D:\Apps\PlanTree\`）后双击 `plantree.exe` 运行；请勿将 `plantree.exe` 脱离同级 `.dll` 与 `data/` 文件夹 |
| **Android 通用安装包** | `PlanTree-v2.0.7-android-universal.apk` | 包含 `arm64-v8a` / `armeabi-v7a` / `x86_64`，支持离线使用、自托管多端实时同步、系统锁屏提醒与 JSON 备份导出 |

- **系统要求**：Windows 10（1903+）或 Windows 11（64 位）；Android 手机/平板。如 Windows 提示缺少 `VCRUNTIME140.dll`，安装微软官方 Visual C++ Redistributable (x64) 即可。
- **首次运行提示**：开源未签名安装包首次运行可能出现 Windows SmartScreen 提醒，点击「更多信息 → 仍要运行」即可。
- **校验文件完整性（可选）**：下载同版本 `SHA256SUMS.txt`，在 PowerShell 中运行：
  ```powershell
  Get-FileHash .\PlanTree-v2.0.7-windows-x64-setup.exe -Algorithm SHA256
  ```
- **自托管多端同步服务端**：提供基于 Go + SQLite 的单容器 Docker 自托管服务（内置 `/admin` Web 管理台、标准 SMTP 邮箱服务与字段级冲突合并），部署步骤见 [server/README.md](server/README.md)。
- **本地数据存储位置**：
  - 离线任务库与设置：`%USERPROFILE%\Documents\plantree.sqlite`（在线账号按服务器与用户 ID 独立分库存放）
  - 桌面便笺、分栏布局与同步配置：`%APPDATA%\PlanTree\`（Refresh 凭据保存于系统安全凭据库）
- 更多日常操作与常见问题请查阅完整 [使用手册（对外使用文档.md）](对外使用文档.md)。

---

### 系统架构与技术栈

客户端依赖方向严格单向：**`presentation → domain ← data`**，`core` 提供横切基础能力；`domain/` 为纯 Dart 业务逻辑与算法，完全不依赖 Flutter、Drift 或平台插件，由 Windows 桌面端与 Android 移动端共享；平级 `server/` 目录为独立 Go 自托管同步服务。

```mermaid
flowchart LR
    P["presentation/\n桌面壳层 · 移动工作区 · Riverpod"] --> D["domain/\n纯 Dart 模型 · 仓储接口 · 业务算法"]
    DA["data/\nDrift SQLite v3 · 同步引擎 · 仓储"] --> D
    C["core/\nLinear 主题 · 平台适配 · HTTP/SSE"]
    M["main.dart\nComposition Root 依赖装配"] --> P
    M --> DA
    M --> C
    C <-->|"REST + SSE (可选在线同步)"| S["server/\nGo 1.27.4 + SQLite WAL · /admin · SMTP"]
```

| 类别 | 已验证版本与说明 |
| :--- | :--- |
| 客户端框架与语言 | Flutter `3.50.1`（Stable）、Dart `3.14.0`（Windows x64 & Android）、`material_ui` `1.11.1` |
| 状态管理与本地库 | `flutter_riverpod` `3.5.0`、`drift` `2.35.4` + `drift_flutter` `0.3.1`（`schemaVersion = 4`，SQLite WAL） |
| 凭据与平台集成 | `flutter_secure_storage` `10.3.4`、`window_manager`、`tray_manager`、`local_notifier`、`launch_at_startup`、`file_selector`、Android Kotlin `AlarmManager` + SAF |
| 同步服务端 | Go `1.27.4`（标准库 `net/http` / `net/smtp` / `embed.FS`）、纯 Go SQLite（`modernc.org/sqlite` WAL）、Argon2id + JWT + AES-256-GCM、Docker 单容器 |
| 构建与打包 | Visual Studio Build Tools C++、Inno Setup 6（`installer/plantree.iss`）、Gradle 9.5 + Android SDK 36 |

---

### 本地开发、测试与自托管启动

#### 1. 启动自托管同步服务端（Docker）
```powershell
cd server
if (-not (Test-Path -LiteralPath .env)) { Copy-Item -LiteralPath .env.example -Destination .env }
# 在 .env 中设置 ADMIN_PASSWORD（可选设置 PLANTREE_BIND_HOST=0.0.0.0 供局域网手机连接）
docker compose up --build -d --wait
cd ..
# 浏览器打开 http://127.0.0.1:8080/admin 登录管理后台，配置 SMTP 与注册策略
```

#### 2. 客户端开发、测试与打包
```powershell
# 拉取依赖
flutter pub get

# 调试运行 Windows 桌面版或 Android 模拟器/真机
flutter run -d windows
flutter run -d <android-device-id>

# 修改 Drift 表结构后重新生成代码
dart run build_runner build --delete-conflicting-outputs

# 客户端检查和测试。发布时启用当前及旧版 Go 服务联调，共 362 项。
dart analyze --fatal-infos
flutter test --no-pub

# 服务端静态检查与全量测试（9 个 Go 包）
cd server
go vet ./...
go test -race ./...
cd ..

# 一键打包 Windows 安装版 (.exe)、便携版 (.zip) 与 SHA256SUMS.txt 至 dist/
.\scripts\package_release.ps1

# 构建 Android 正式签名通用安装包（本机配置 gitignored 的 android/key.properties 或签名环境变量；仅本地预览可改设 PLANTREE_ANDROID_PREVIEW_SIGNING=true）
flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=2.0.7
```

#### 项目文档索引
- [对外使用文档.md](对外使用文档.md)：完整面向终端用户的功能说明、同步指南与 FAQ
- [server/README.md](server/README.md)：自托管 Docker Compose 部署、`/admin` 管理台、HTTPS 反代与备份恢复
- [V2.0开发计划.md](V2.0开发计划.md)：V2.0 架构方案、同步协议与验收记录
- [开发计划.md](开发计划.md)：V1.0 切片演进与里程碑记录
- [AGENTS.md](AGENTS.md)：架构分层、数据模型契约、Linear UI 设计规范与工程验证门禁

---

### 版本历史与开源协议

- **V1.0 / V1.0.1（归档于 `release/v1` 分支）**：Windows 单机本地优先完整版（四层日历、可调三栏时间轴、目标树思维导图拖拽、桌面当日便笺、托盘/自启/提醒、JSON 备份恢复、SHA-256 校验自动更新）。
- **V2.0.0**：离线/在线双模式、Go + SQLite 单容器自托管同步服务、字段级并发合并与冲突副本保护、内置 `/admin` Web 管理台、标准 SMTP 邮箱验证（注册/绑定/找回/用户名或邮箱登录）、改密全端退出、密码框显隐切换及 Android 移动端。
- **V2.0.1**：幂等化 V1 → V2 数据库迁移并恢复桌面便笺、修复 Windows 内置自动更新离体启动失败、新增 GitHub API 限流（`403`/`429`）自动降级更新通道、支持免先检测服务器直接连接同步、正式签名 Android APK 与修复服务端 `.env.example` 默认配置。
- **V2.0.2**：重构「连接同步服务器」等账号弹窗交互与 Linear Crisp Light 布局（顶部常驻全宽双等分登录/注册切换、按需自动探测注册与找回密码能力、服务器地址同行等高「检测」按钮、紧凑单容器分组离线任务选择器及固定头尾分割线框架）。
- **V2.0.3**：账号登录新增可选「记住密码（系统加密保存）」（DPAPI/Keystore 加密存储、切回离线重连自动回填、取消勾选/改密/邮箱重置自动清除），Windows 软件内自动更新改由原生 Win32 `CREATE_NO_WINDOW` 启动以彻底消除 PowerShell 弹窗，并修复桌面当日便笺启动与焦点切换时的边框灰边闪动问题。
- **V2.0.4**：全面升级 Android 移动端体验——新增日视图交互式时间轴、四尺度日历跟手横滑切周期、应用内 GitHub Releases 更新检查与 SHA-256 校验安装；彻底重构移动端目标树（桌面同韵 `196×86` 紧凑卡片、3 级 LOD 平滑过渡、惯性滑动与双击缩放、`48×48` 复选框触控区、独立屏幕方向与树图排布、横屏 `64px` 左侧导航轨、长按拖拽改挂/悬停 `600ms` 自动展开/顶部无遮挡解绑条、节点快捷操作表与「添加子任务」、底部抽屉关联复盘树一键跳转聚焦）及 Crisp Light 风格移动端退出确认弹窗；同时将 Windows 便携版更新解压改用 .NET 内置 `ZipFile` 消除 `PSModulePath` 模块冲突。
- **V2.0.5**：客户端与服务端架构加固——修复远端改密成功但本地保存/切换失败时误关活跃数据库的问题，新增清晰的改密恢复态与跨重启屏蔽作废凭据回填；统一 Windows 与 Android 编辑器按实际变更字段提交与父子改挂/撤销的 `expectedParentId` 事务乐观锁，合并常规与离线导入 Pull 游标逻辑，优化目标树多根森林布局至 `O(N)`；修复 Android 设置页「任务通知」与「准时提醒」仅可开启无法关闭的问题（支持应用内一键开关即时生效并自动衔接系统权限授权）；自托管 Go 服务端将快照恢复 `rotate-sync-epoch` 收束为单事务原子吊销设备/管理员会话、作废未消费邮箱验证码与轮换同步世代，后台设置更新移入 SQLite 写事务防并发覆盖，并新增 `24 MiB` 同步单提交体积护栏。
- **V2.0.6**　支持双端手动输入排期时间和同日重叠确认，并为四个尺度的任务增加可同步色标。在线色标需升级自托管服务。[服务端升级说明](server/README.md#升级至-v206-使用任务色标)
- **V2.0.7（当前正式版）**　Windows 目标树支持在画布空白处右键新建四种任务，日视图改进了时间块显示和键盘操作。Android 可在周、月日历中点选日期，在年历查看各月任务分布。时间轴支持三档缩放，目标树缩小时更易阅读。优化了横屏输入、子任务创建和设置页操作。此次更新沿用 v2.0.6 的服务端与数据库。

本项目采用 [**MIT License**](LICENSE) 开源。

---

<a id="english"></a>

## English

### Overview

**PlanTree** is a **local-first**, multi-scale calendar and task planner for **Windows 10/11 (x64)** and **Android**, paired with an optional **self-hosted single-container Go + SQLite sync server**. Built around a restrained **Linear Crisp Light** aesthetic, it organizes goals across **Day / Week / Month / Year** scales, connects daily tasks to long-term goals via a **cross-scale attribution tree**, and combines an optional **Day Timeline**, a **standalone Desktop Today Note widget**, **built-in `/admin` Web console**, **SMTP email auth**, and **native background reminders**.

- **Offline-First, Sync When You Want**: Works completely offline out of the box with local SQLite (WAL) and versioned JSON backup/restore. Enter your self-hosted server URL anytime to switch into Online Mode, optionally merge local offline tasks, and sync across Windows and Android in real time.
- **Field-Level Conflict Merging**: Splits tasks into 8 independent field groups with per-field logical clocks—disjoint edits merge automatically, while concurrent title/note edits preserve the losing copy in an in-app Conflict Viewer so text is never silently lost.
- **No Mechanical Progress Rollups**: Parent-child attribution forms a strict partial-order forest (`parent.granularity > child.granularity`, acyclic by construction) purely for attribution & reflection—child edits never silently mutate parent status or show artificial percentage bars.

---

### Key Features

- **Four-Scale Calendar & Independent Toggles**: Toggle Day / Week / Month / Year views independently (enforcing at least 1 active view) with `Year → Month → Week → Day` drill-down, cross-month ISO week boundary pills & Monday–Sunday hover tooltips, and unified two-state current-period navigation.
- **Resizable 3-Pane Day View & Timeline**: Manually drag crisp 1px splitters between Reference Sidebar, Task List (with 3-day progressive overdue drawer), and `00:00–24:00` Timeline. Supports 15m snap scheduling, blank click/drag-create, edge resize, overlap columns, `20%–250%` cursor-anchored scroll zoom, right-click pan, configurable low-zoom drag-lock threshold, and 4-second Undo.
- **Typed Scheduling with Overlap Confirmation.** Enter `09:15` or `915` on Windows or Android. When a schedule overlaps another task on the same day, adjust the time or confirm to keep both tasks.
- **Task Colors.** Set or clear one of six preset colors for tasks at any scale. Colors sync across devices and carry over to task copies and JSON backups.
- **Cross-Scale Target Tree & Mind-Map Drag Reparenting**: Switch between visual Tree Graph and indented List view plus a right-side attribution drawer. Drag cards onto coarser-granularity parents with live preview branches, auto-expand, detach-to-root zone, right-click canvas pan, 60fps edge auto-scroll, and 4-second Undo.
- **Quick task creation on Windows.** Right-click empty space in the tree graph to start a yearly, monthly, weekly or daily task. The editor uses the selected calendar date and lets you change the period or choose a parent.
- **Standalone Desktop Today Note**: Isolated child process bound via Win32 Job Objects & `WM_COPYDATA` (List / Timeline / Dual-pane modes, date paging, always-on-top, lock guard, opacity presets, saved geometry).
- **Self-Hosted Multi-Device Sync, Admin Console & Email Auth (New in V2.0)**:
  - **Offline ↔ Online Switching**: Left-rail sync indicator, inline offline-task merge wizard, saved server/username, loopback & opt-in risk-confirmed HTTP support, and OS secure credential storage (`flutter_secure_storage`).
  - **Go + SQLite Sync Server**: Single ~20MB Docker image with REST + SSE push notifications, `sync_epoch` restore safety, atomic parent-delete child detachment, `TRUSTED_PROXY_CIDRS` real-IP rate limiting, and periodic expiry pruning.
  - **Built-in `/admin` Web Console & Standard SMTP**: Manage users, revoke device sessions, configure registration & standard SMTP live (AES-256-GCM encrypted at rest + one-click test email), and download consistent SQLite hot backups. Supports email-verified registration, username or email login (legacy username-only accounts stay compatible and can bind email anytime), email password reset, password show/hide toggle, and full multi-device logout on password change.
- **Android.** Tap a date in the week or month calendar to see its agenda, scan the year by month, and zoom the daily timeline. Long-press tasks for more actions. Local reminders, optional sync and JSON backup are available on Android.
- **Windows Desktop Lifecycle & Verified Auto-Update**: Single-instance mutex (`--dev-instance=<name>` opt-in multi-instance), configurable close behavior, `--minimized` flicker-free startup, cross-midnight background reminders, and SHA-256 verified GitHub Releases auto-update.

---

<a id="download--install"></a>

### Download & Install

Download `v2.0.7` from [GitHub Releases](https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.7) and choose the file for your device.

| Package | Example File | Notes |
| :--- | :--- | :--- |
| **Windows Installer (Recommended)** | `PlanTree-v2.0.7-windows-x64-setup.exe` | Single-file Inno Setup wizard (Simplified Chinese & English), installs per-user without admin privileges, preserves local SQLite data across upgrades |
| **Windows Portable Archive** | `PlanTree-v2.0.7-windows-x64-portable.zip` | Extract the full archive to a fixed folder (e.g. `D:\Apps\PlanTree\`) and launch `plantree.exe` alongside its `.dll` files and `data/` folder |
| **Android Universal APK** | `PlanTree-v2.0.7-android-universal.apk` | Universal `arm64-v8a` / `armeabi-v7a` / `x86_64` build with local-first mobile workspace, self-hosted sync, native system reminders, and JSON export/restore |

- **Requirements**: Windows 10 (1903+) or Windows 11 (64-bit); Android devices.
- **Verify the download.** Run `Get-FileHash .\PlanTree-v2.0.7-windows-x64-setup.exe -Algorithm SHA256` and compare the result with the matching line in `SHA256SUMS.txt`. Substitute the portable ZIP or APK filename if needed.
- **Self-Hosted Sync Server**: Single-container Go + SQLite server with built-in `/admin` Web console, standard SMTP email verification, and field-level conflict resolution — see [server/README.md](server/README.md).
- **Local Data Paths**: Offline SQLite database at `%USERPROFILE%\Documents\plantree.sqlite` (online accounts use isolated account databases); desktop note, layout & sync metadata at `%APPDATA%\PlanTree\`.
- Full user guide (Chinese): [对外使用文档.md](对外使用文档.md).

---

<a id="tech-stack--architecture"></a>

### Tech Stack & Architecture

Strict unidirectional client layers: **`presentation → domain ← data`**, with cross-cutting utilities and Windows/Android adapters isolated under `core/`. Pure Dart rules under `domain/` and `core/utils/` are shared across Windows and Android; the self-hosted Go sync service lives cleanly in `server/`.

- **Client Stack**: Flutter `3.50.1` · Dart `3.14.0` · `flutter_riverpod` `3.5.0` · `drift` `2.35.4` / `drift_flutter` `0.3.1` (`schemaVersion = 4`) · `flutter_secure_storage` `10.3.4` · `window_manager` · `tray_manager` · `local_notifier` · `launch_at_startup` · `file_selector` · Inno Setup 6.
- **Server Stack**: Go `1.27.4` (`net/http`, `net/smtp`, `embed.FS`) · pure-Go SQLite (`modernc.org/sqlite` WAL) · Argon2id + HS256 JWT + AES-256-GCM · Docker Compose.

### Build, Test & Package from Source

```powershell
# Self-hosted sync server
cd server
if (-not (Test-Path -LiteralPath .env)) { Copy-Item -LiteralPath .env.example -Destination .env }
# Configure ADMIN_PASSWORD in .env before the first start.
docker compose up --build -d --wait
cd ..

# Client development, verification & packaging
flutter pub get
flutter run -d windows
dart analyze --fatal-infos
flutter test --no-pub
.\scripts\package_release.ps1
flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=2.0.7
```

> Regenerate Drift code after schema changes with `dart run build_runner build --delete-conflicting-outputs`.

---

<a id="local-backup--data-safety"></a>

### Release History & License

- **V1.0 / V1.0.1 (`release/v1` archive)**: Local-first Windows desktop release with installer, portable ZIP, and SHA-256 verified auto-update.
- **V2.0.0**: Offline/Online dual-mode client, self-hosted Go + SQLite sync server, built-in `/admin` Web console, standard SMTP email verification (register / bind / reset / username-or-email login), full-device password-change logout, password visibility toggle, and Android mobile app.
- **V2.0.1**: Idempotent V1 → V2 SQLite migration with desktop note recovery, reliable Windows detached auto-update launch, automatic GitHub API rate-limit (`403`/`429`) redirect fallback, direct sign-in without mandatory server check, signed Android release APK, and fixed `server/.env.example` SMTP defaults.
- **V2.0.2**: Redesigned account sync dialogs with Linear Crisp Light layout — full-width Login/Register segmented bar, on-demand capability probing for registration & password reset, inline server probe button, compact grouped offline-task import card, and fixed header/footer dialog frame.
- **V2.0.3**: Opt-in OS-encrypted Remember Password (DPAPI/Keystore vault, auto-prefill after disconnect, automatic cleanup on uncheck/change/reset), zero-console-window Win32 `CREATE_NO_WINDOW` in-app updater handoff on Windows, and fixed Desktop Today Note classic gray border flicker on launch/focus changes.
- **V2.0.4**: Major Android mobile upgrade — interactive Day Timeline, smooth horizontal period swipe across Day/Week/Month/Year, in-app SHA-256 verified APK updates, completely redesigned Linear Goal Tree (`196×86` compact cards, 3-tier LOD, animated camera/fling/double-tap zoom, genuine `48×48` checkbox hit targets, independent screen orientation & layout direction, `64px` landscape side rail, long-press drag reparenting with `600ms` hover auto-expand & non-occluding top detach bar, node action sheet with Add Child, bottom-sheet relation tree with jump-to-tree focus), Linear-style mobile exit dialog, and .NET built-in `ZipFile` extraction in the Windows portable updater to eliminate `PSModulePath` conflicts.
- **V2.0.5**: Client & server architecture hardening — keep the active database alive if local sign-out fails after a remote password change with explicit recovery state and restart-safe blocked-password markers; unify diff-only task edits and transactional `expectedParentId` reparent/undo checks across Windows and Android; deduplicate active sync & offline import Pull runners and fix `TreeGraphLayoutService` multi-root layout to `O(N)`; fix Android "Task Notifications" and "Exact Alarms" settings so both can be toggled cleanly on and off in-app while guiding OS authorization when needed; make server `rotate-sync-epoch` atomically revoke device & admin sessions, invalidate unconsumed email codes, and rotate sync epoch in one SQLite transaction, wrap admin settings updates in a single write transaction, and guard sync commits/receipts at `24 MiB`.
- **V2.0.6.** Windows and Android support typed scheduling and same-day overlap confirmation. Tasks at every scale can carry a color that syncs across devices. Upgrade the self-hosted server to use colors online. [Server upgrade guide](server/README.md#升级至-v206-使用任务色标)
- **V2.0.7 (current release).** Create tasks from the Windows tree canvas and navigate the day view by keyboard. Android adds date selection in week and month views, a year overview, three timeline zoom levels and clearer tree labels. Task editing, landscape input and settings now work better on small screens. The v2.0.6 server and database remain compatible.

Licensed under the [**MIT License**](LICENSE). See [AGENTS.md](AGENTS.md), [V2.0开发计划.md](V2.0开发计划.md), and [开发计划.md](开发计划.md) for engineering standards and milestone history.
