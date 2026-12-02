<div align="center">

# PlanTree

**本地优先的多时间尺度日历与任务规划桌面应用**  
*A Local-First Multi-Scale Calendar & Task Planner for Windows Desktop*

[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11%20x64-0078D6?style=flat-square)](#download--install)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B?style=flat-square)](#tech-stack--architecture)
[![Dart](https://img.shields.io/badge/Dart-3.14.0-0175C2?style=flat-square)](#tech-stack--architecture)
[![Storage](https://img.shields.io/badge/Storage-Local%20SQLite-003B57?style=flat-square)](#local-backup--data-safety)
[![License: MIT](https://img.shields.io/badge/License-MIT-4F46E5?style=flat-square)](LICENSE)

[**简体中文**](#简体中文) · [**English**](#english) · [**下载安装 / Releases**](https://github.com/se-treasurew/PlanTree/releases) · [**完整使用手册**](对外使用文档.md)

</div>

---

<a id="简体中文"></a>

## 简体中文

### 项目简介

**PlanTree** 是一款面向 **Windows 10 / 11（64 位）** 的本地优先（Local-First）多时间尺度日历与任务规划软件，采用克制锐利的 **Linear Crisp Light** 桌面设计语言。它用 **日 / 周 / 月 / 年** 四层日历视图组织不同颗粒度的目标，通过 **跨级关联复盘树** 将日常执行归因到中长期目标，并提供可选的 **日时间轴**、**独立桌面当日便笺**、**系统托盘驻留** 与 **本地后台提醒**。

- **完全本地优先**：无需账号、不依赖网络，所有任务与配置保存在本机 SQLite（WAL 模式），支持版本化 JSON 备份与空库单事务恢复。
- **反机械进度回算**：跨级关联遵循严格偏序森林（`父粒度 > 子粒度`，天然无环），仅用于目标归因与复盘，绝不自动篡改父任务状态或展示虚假百分比进度条。
- **纯桌面级交互**：无 Material 重阴影与水波纹，支持窗口内快捷键、全局右键菜单、可拖拽三栏分屏、时间轴滚轮缩放、目标树思维导图式拖拽改父以及零闪窗开机自启。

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

#### 3. 跨级关联复盘树与目标树总览
- **树形图 / 列表双视图**：支持横向树 / 纵向树切换、单击父节点折叠/展开子树、全局筛选（全部 / 仅待办 / 仅关联树）及右侧滑出「关联复盘树」抽屉。
- **思维导图式拖拽改父节点**：按住任意日 / 周 / 月节点卡片拖向更粗粒度父节点即可实时重挂（合法目标高亮 + 靛蓝预览连线 + `松开挂载` / `松开 · 跨周期` 提示 + 松手自动展开折叠目标 + 4 秒撤销），拖至顶部放置区可一键解绑为独立根节点。
- **超大树视野操控**：与时间轴统一支持**右键随时拖动画布**（任意位置起拖 `> 4px` 平移，原地右键照常弹出菜单）、左键拖节点近四边 **60fps 自动滚屏**、拖拽中按住右键同步拖画布以及滚轮缩放至最低 `25%`。
- **安全删除父任务**：删除含子任务的父节点前明确提示受影响直接子任务数，确认后在单事务中解除直接子节点挂载再软删除父节点，绝不级联破坏子树。

#### 4. 独立进程桌面当日便笺
- 以独立子进程运行（与主进程通过 Win32 Job Object 绑定生命周期与 `WM_COPYDATA` 实时同步，彻底隔离渲染上下文且主进程退出零残留），不占任务栏与 `Alt+Tab`。
- 支持 **清单 / 时间轴 / 双栏** 三态视图（点「双栏」沿就近屏幕边缘向内平滑展开）、日期左右翻页与一键回今日、始终置顶、锁定防误触、透明度切换及位置/宽度记忆。

#### 5. Windows 桌面生命周期、后台提醒与本地备份
- **单实例保护与托盘驻留**：Win32 命名互斥锁防止重复多开（再次启动直接唤醒已有窗口）；关闭窗口支持「每次询问 / 最小化到托盘 / 直接退出」三种可配置策略。
- **零闪窗开机自启**：开启后注册带 `--minimized` 参数的登录自启项，开机直接静默驻留托盘、无白窗闪烁、不抢占焦点。
- **跨午夜后台系统通知**：每 30 秒串行扫描到期已排期日任务，支持跨午夜提前提醒（如次日 `00:10` 提前 `30` 分钟在前一日 `23:40` 触发）、启动/休眠恢复补发、去重防重发及改期自动重置。
- **版本化 JSON 备份与恢复**：原生文件对话框导出含软删除历史的版本化 JSON；恢复严格限定在完全空库时于单事务内按 `年 → 月 → 周 → 日` 顺序校验写入，异常整批回滚。
- **自动检测与一键安全更新**：支持启动后台检查 GitHub Releases 新版本（可在设置中关闭，仅只读拉取版本号，不上传任何本地数据），支持立即更新（强制校验 `SHA256SUMS.txt` 后自动升级重启）、稍后提醒、跳过此版本及设置页随时手动检查。

---

### 下载与安装

请前往 GitHub [Releases 页面](https://github.com/se-treasurew/PlanTree/releases) 下载最新 Windows（64 位）发行包：

| 发行形态 | 文件名示例 | 适用人群与特点 |
| :--- | :--- | :--- |
| **Windows 安装版（推荐）** | `PlanTree-v2.0.0-windows-x64-setup.exe` | 单文件 Inno Setup 中文/英文向导，默认安装至当前用户目录（**无需管理员权限**），自动创建开始菜单与桌面快捷方式，覆盖升级不丢失本地数据 |
| **Windows 绿色便携版** | `PlanTree-v2.0.0-windows-x64-portable.zip` | 免安装，完整解压至固定目录（如 `D:\Apps\PlanTree\`）后双击 `plantree.exe` 运行；请勿将 `plantree.exe` 脱离同级 `.dll` 与 `data/` 文件夹 |
| **Android 通用安装包** | `PlanTree-v2.0.0-android-universal.apk` | 支持离线使用与自托管服务器多端实时同步、系统锁屏任务提醒与 JSON 备份导出 |

- **系统要求**：Windows 10（1903+）或 Windows 11（64 位）；Android 手机/平板。如 Windows 提示缺少 `VCRUNTIME140.dll`，安装微软官方 Visual C++ Redistributable (x64) 即可。
- **首次运行提示**：开源未签名安装包首次运行可能出现 Windows SmartScreen 提醒，点击「更多信息 → 仍要运行」即可。
- **校验文件完整性（可选）**：下载同版本 `SHA256SUMS.txt`，在 PowerShell 中运行：
  ```powershell
  Get-FileHash .\PlanTree-v2.0.0-windows-x64-setup.exe -Algorithm SHA256
  ```
- **自托管多端同步服务端**：提供基于 Go + SQLite 的单容器 Docker 自托管服务（内置 `/admin` Web 管理台、标准 SMTP 邮箱验证注册/登录/找回与字段级冲突合并），部署步骤见 [server/README.md](server/README.md)。
- **本地数据存储位置**：
  - 任务与设置数据库：`%USERPROFILE%\Documents\plantree.sqlite`
  - 桌面便笺与分栏布局配置：`%APPDATA%\PlanTree\`
- 更多日常操作与常见问题请查阅完整 [使用手册（对外使用文档.md）](对外使用文档.md)。

---

### 系统架构与技术栈

依赖方向严格单向：**`presentation → domain ← data`**，`core` 提供横切基础能力；`domain/` 为纯 Dart 业务逻辑与算法，不依赖 Flutter、Drift 或任何 Windows 插件，已为 V1.5 增量同步（UUIDv7 / `updated_at` / 软删除）与 V2.0 Android 适配做好分层预留。

```mermaid
flowchart LR
    P["presentation/\nRiverpod 状态 · 视图 · 交互组件"] --> D["domain/\n纯 Dart 模型 · 仓储接口 · 业务算法"]
    DA["data/\nDrift SQLite · 迁移快照 · 本地仓储"] --> D
    C["core/\nLinear 主题 · ISO 周期工具 · Windows 平台层"]
    M["main.dart\nComposition Root 依赖装配"] --> P
    M --> DA
    M --> C
```

| 类别 | 已验证版本与说明 |
| :--- | :--- |
| 框架与语言 | Flutter `3.50.1`（Stable）、Dart `3.14.0`（Windows x64）、`material_ui` `1.11.1` |
| 状态管理 | `flutter_riverpod` `3.5.0` |
| 本地数据库 | `drift` `2.35.4` + `drift_flutter` `0.3.1`（`schemaVersion = 2`，SQLite WAL） |
| Windows 集成 | `window_manager` `0.7.1`、`tray_manager` `0.9.1`、`local_notifier` `0.1.6`、`launch_at_startup` `0.5.1`、`file_selector` `1.1.0` |
| 构建与打包 | Visual Studio Build Tools C++ + Windows SDK、Inno Setup 6（`installer/plantree.iss`） |

---

### 本地开发、测试与打包

#### 前置环境
- Windows 10/11（64 位）
- Flutter SDK `3.50.1+`（Dart `3.14.0+`）与 Visual Studio C++ 桌面开发工具链
- （可选，仅构建安装包需要）Inno Setup 6（`winget install -e --id JRSoftware.InnoSetup`）

#### 常用命令

```powershell
# 1. 拉取依赖
flutter pub get

# 2. 调试运行 Windows 桌面版
flutter run -d windows

# 3. 修改 Drift 表结构后重新生成代码
dart run build_runner build --delete-conflicting-outputs

# 4. 静态分析与全量自动化测试（125 项单元 / 仓储 / Widget 测试）
dart analyze
flutter test

# 5. 构建 Windows Release 版本
flutter build windows --release

# 6. 一键打包安装版 (.exe)、便携版 (.zip) 与 SHA256SUMS.txt 至 dist/
.\scripts\package_release.ps1
```

#### 项目文档索引
- [对外使用文档.md](对外使用文档.md)：完整面向终端用户的功能说明与 FAQ
- [开发计划.md](开发计划.md)：V1.0 切片演进与全部已完成里程碑记录
- [AGENTS.md](AGENTS.md)：架构分层、数据模型契约、Linear UI 设计规范与工程验证门禁
- [V2.0开发计划.md](V2.0开发计划.md)：Windows 与 Android 同步、服务端及 CI 验收进度
- [自托管服务](server/README.md)：Docker Compose 启动、HTTPS、账号与数据库备份

---

### 版本路线图与开源协议

- **V1.0（已交付）**：Windows 单机本地优先完整版（四层日历、时间轴、复盘树、桌面便笺、托盘/自启/提醒、JSON 备份恢复、安装包与便携版分发）。
- **V1.5（规划预留）**：基于既有 UUIDv7 主键、`updated_at` 与软删除机制的增量双向同步。
- **V2.0（`v2` 预览分支）**：自托管同步服务、Windows 在线模式和 Android 触屏客户端。[V2 使用说明](对外使用文档.md#10-v2-预览版与跨设备同步)

本项目采用 [**MIT License**](LICENSE) 开源。

---

<a id="english"></a>

## English

### Overview

**PlanTree** is a **local-first**, multi-scale calendar and task planner built with Flutter for **Windows 10 / 11 (x64)** desktop, designed around a restrained **Linear Crisp Light** aesthetic. It organizes goals across **Day / Week / Month / Year** scales, connects daily execution to long-term goals via a **cross-scale attribution tree**, and integrates an optional **Day Timeline**, a **standalone Desktop Today Note widget**, **system tray residency**, and **local background reminders**.

- **Truly Local-First**: Zero accounts, zero cloud calls. All tasks and settings live in local SQLite (WAL mode) with versioned JSON backup and atomic empty-database restore.
- **No Mechanical Progress Rollups**: Parent-child attribution forms a strict partial-order forest (`parent.granularity > child.granularity`, acyclic by construction) strictly for attribution & reflection—child edits never silently mutate parent status or render artificial percentage bars.
- **Desktop-Native Ergonomics**: Zero Material drop shadows or ink ripples; includes window shortcuts, instant right-click menus, manually resizable 3-pane Day View, zoomable timeline, mind-map drag reparenting on the Target Tree, and zero-flash minimized startup.

---

### Key Features

- **Four-Scale Calendar & Independent Toggles**: Toggle Day / Week / Month / Year views independently (enforcing at least 1 active view) with `Year → Month → Week → Day` drill-down, cross-month ISO week boundary pills & Monday–Sunday range hover tooltips, and unified two-state current-period navigation (`Today / This Week / This Month / This Year` badge vs `↩` return button).
- **Resizable 3-Pane Day View & Timeline**: Drag crisp 1px splitters between Left Reference Sidebar, Center Task List (with 3-day progressive overdue drawer), and Right `00:00–24:00` Timeline (double-click to reset; layout persisted locally). Supports drag-to-schedule (15m snap, 30m default), blank click/drag-create, edge resize, overlap columns, **`20%–250%` cursor-anchored scroll zoom**, right-click pan, configurable **`0%–100%` low-zoom drag-lock threshold**, and 4-second Undo.
- **Cross-Scale Target Tree & Mind-Map Drag Reparenting**: Switch between interactive visual Tree Graph (horizontal/vertical, click-to-collapse) and indented List view, plus a right-side attribution drawer. Drag any Day/Week/Month card onto a coarser-granularity parent with live indigo preview branches, auto-expand on drop, top-center detach-to-root drop zone, **right-click canvas pan**, **60fps edge auto-scrolling**, **mid-drag right-click canvas pan**, `25%–180%` zoom, and 4-second Undo.
- **Standalone Desktop Today Note**: Runs in an isolated child process bound via Win32 Job Objects & `WM_COPYDATA` (zero render contention, zero orphan processes). Supports List / Timeline / Dual-pane modes, date paging, always-on-top pin, lock guard, opacity presets, and saved geometry.
- **Windows Desktop Lifecycle, Auto-Update & Local Backup**: Win32 named mutex single-instance guard, configurable close behavior (Ask / Minimize to Tray / Exit), `--minimized` flicker-free launch at startup, 30-second background reminder polling with cross-midnight early alerts & sleep-resume catch-up, optional GitHub Releases update check with SHA-256 verified auto-update (Update Now / Remind Later / Skip Version / manual check in Settings), and versioned JSON export/restore via native file dialogs.

---

<a id="download--install"></a>

### Download & Install

Grab the latest Windows x64 binaries from [GitHub Releases](https://github.com/se-treasurew/PlanTree/releases):

| Package | Example File | Notes |
| :--- | :--- | :--- |
| **Windows Installer (Recommended)** | `PlanTree-v2.0.0-windows-x64-setup.exe` | Single-file Inno Setup wizard (Simplified Chinese & English), installs per-user without admin privileges, preserves local SQLite data across upgrades |
| **Windows Portable Archive** | `PlanTree-v2.0.0-windows-x64-portable.zip` | Extract the full archive to a fixed folder (e.g. `D:\Apps\PlanTree\`) and launch `plantree.exe` alongside its `.dll` files and `data/` folder |
| **Android Universal APK** | `PlanTree-v2.0.0-android-universal.apk` | Local-first mobile workspace with self-hosted multi-device sync, native system reminders, and JSON export/restore |

- **Requirements**: Windows 10 (1903+) or Windows 11 (64-bit); Android devices.
- **Verify SHA-256**: Compare against `SHA256SUMS.txt` using `Get-FileHash .\PlanTree-v2.0.0-windows-x64-setup.exe -Algorithm SHA256`.
- **Self-Hosted Sync Server**: Single-container Go + SQLite server with built-in `/admin` Web console, standard SMTP email verification, and field-level conflict resolution — see [server/README.md](server/README.md).
- **Local Data Paths**: SQLite database at `%USERPROFILE%\Documents\plantree.sqlite`; desktop note & Day View pane preferences at `%APPDATA%\PlanTree\`.
- Full user guide (Chinese): [对外使用文档.md](对外使用文档.md).

---

<a id="tech-stack--architecture"></a>

### Tech Stack & Architecture

Strict unidirectional layers: **`presentation → domain ← data`**, with cross-cutting utilities and Windows adapters isolated under `core/`. All business rules, ISO-8601 week math, tree assembly, timeline collision layout, and pane sizing live in pure Dart under `domain/` and `core/utils/`.

- **Core Stack**: Flutter `3.50.1` · Dart `3.14.0` · `flutter_riverpod` `3.5.0` · `drift` `2.35.4` / `drift_flutter` `0.3.1` (`schemaVersion = 2`) · `window_manager` · `tray_manager` · `local_notifier` · `launch_at_startup` · `file_selector` · Inno Setup 6.

### Build, Test & Package from Source

```powershell
flutter pub get
flutter run -d windows
dart analyze
flutter test
flutter build windows --release
.\scripts\package_release.ps1
```

> Regenerate Drift code after schema changes with `dart run build_runner build --delete-conflicting-outputs`.

---

<a id="local-backup--data-safety"></a>

### Roadmap & License

- **V1.0 (Delivered)**: Local-first Windows desktop release with installer and portable ZIP distribution.
- **V1.5 (Reserved)**: Incremental bidirectional sync built on existing client-side UUIDv7 IDs, `updated_at` timestamps, and soft-delete records.
- **V2.0 (preview branch `v2`)**: Self-hosted sync, an online Windows workspace, and a touch-focused Android app. [Server guide](server/README.md)

Licensed under the [**MIT License**](LICENSE). See [AGENTS.md](AGENTS.md) and [开发计划.md](开发计划.md) for engineering standards and milestone history.
