# PlanTree V1.0 项目与工程规范

## 1. 产品定位与版本范围

PlanTree 是本地优先（Local-First）的多时间尺度日历与任务规划软件，提供日、周、月、年四层日历/任务视图、跨级关联复盘树与可选日时间轴。V1.0 仅面向 **Windows 桌面端单机版**，本地 SQLite 持久化。

`release/v1` 按下列 V1 规范归档。`v2` 分支的任务同步、账号登录、自托管服务端与 Android 属于已批准的范围，具体交付以 [V2.0 开发计划](V2.0开发计划.md) 为准。V2 默认保持离线，任务界面通过 Repository 访问本地库，平台适配仍留在 `core/platform/`。新增客户端依赖须对应计划中已批准的切片。

V2 同步使用 `flutter_secure_storage` 持久化刷新凭据，并直接声明已在锁文件中的 `crypto`、`path_provider`，用于账号分库标识和平台应用目录。

- **V1.5 增量双向同步预留：** V1.0 保留客户端生成的 UUIDv7 主键、业务 `updated_at`、软删除记录和数据库迁移路径。所有数据访问统一经过 Repository，V1.0 不实现云端网络请求或同步协议。
- **V2.0 Android 适配预留：** 核心业务规则与算法使用纯 Dart，与 Windows 平台 API 及 Flutter UI 解耦；桌面平台能力封装在 `core/platform/`，复用任务展示与编辑组件保持自适应宽度约束。
- **V1.0 范围外（严禁实现）：** 账号登录、任务云端同步请求、动态循环任务引擎（RFC 5545）、多主题切换 UI、Android 端 UI。使用任务复制满足常见重复录入需求。（例外：经开发者明确授权，支持面向公开 GitHub Releases 的只读版本检查与官方校验安装包下载，可在设置中关闭自动检测，且绝不上传任何本地任务、设置或用户标识。）

---

## 2. 锁定技术栈与依赖

未经开发者确认，严禁在 `pubspec.yaml` 中添加下列名单之外的第三方依赖。

| 用途 | 依赖与约束 |
| :--- | :--- |
| 框架 | Flutter Stable、Windows Desktop、Dart 3+、空安全与严格 lint |
| 状态管理 | `flutter_riverpod`（优先手写 `NotifierProvider` / `AsyncNotifierProvider`，不引入 `riverpod_generator`） |
| 本地数据库 | `drift`、`drift_flutter`（内置 Windows SQLite 依赖与默认存储路径），配合 `drift_dev` 和 `build_runner` 生成代码 |
| 文件选择 | `file_selector`（Flutter 官方插件，用于 Slice 5 JSON 备份导出与恢复文件选取） |
| Windows 集成 | `window_manager`、`tray_manager`、`local_notifier`、`launch_at_startup` |
| 工具 | `uuid`（新建任务统一使用 `Uuid().v7()`）、`intl` |

Slice 1 记录实际验证过的 Flutter、Dart 与插件版本，并提交 `pubspec.lock`。平台适配层仅使用所锁定版本的公开 API。升级插件时必须检查 SDK 要求与 API 变化，并重新验证 Windows 构建与受影响的桌面行为。

---

## 3. 分层与目录架构

依赖方向严格单向：`presentation → domain ← data`，`core` 提供横切基础能力。`main.dart` 作为依赖装配点（Composition Root），可同时引用各层并将 Repository 与平台服务实现注入调用方。UI 与控制器仅通过抽象接口访问数据，严禁直接引用 Drift 或具体仓储实现。

```text
lib/
├── main.dart               # 应用入口与依赖装配
├── core/
│   ├── theme/              # AppTokens、Linear Crisp Light ThemeData 与中文字体栈
│   ├── utils/              # 纯 Dart ISO-8601 周、周期解析与分钟换算
│   └── platform/           # 窗口、托盘、通知、自启抽象接口 + Windows 适配 + 非桌面兜底
├── domain/
│   ├── models/             # TaskItem、TaskTreeNode、Granularity、TaskStatus、AppSettings
│   ├── repositories/       # TaskRepository、SettingsRepository 抽象接口
│   └── services/           # 关联与复盘树、逾期与顺延、时间轴吸附与碰撞算法
├── data/
│   ├── local/              # Drift 表定义、AppDatabase、迁移与 Schema 快照
│   └── repositories/       # LocalTaskRepository、LocalSettingsRepository
└── presentation/
    ├── providers/          # Riverpod 状态与控制器
    ├── shell/              # 极窄左导航、工作区、窗口内快捷键
    ├── views/              # day/ | week/ | month/ | year/ | tree_review/ | settings/
    └── widgets/            # 顶部日期导航与迷你月历、任务编辑器、关联树抽屉、逾期折叠条、复用组件
```

- `domain/` 仅包含不可变纯 Dart 模型、抽象接口与业务服务，可引用 `core/utils/` 纯 Dart 工具；**严禁**直接或间接引用 Flutter（如 `package:flutter/material.dart`）、Drift 或任何平台插件。
- 任务和设置均通过各自 Repository 读写；窗口、托盘、通知、自启插件调用统一封装在 `core/platform/` 的 Windows 适配层后。
- ISO 周与周期换算、树组装、逾期/顺延、时间轴拖拽吸附与碰撞排版必须写在 `core/utils/` 或 `domain/services/` 并配备单元测试。Widget 的 `build()` 只负责展示与事件接线，严禁包含业务规则、SQL 查询或复杂坐标计算。
- 复用任务组件（`TaskTile`、`TaskEditor`、`TreeNodeRow` 等）不得写死桌面宽屏像素，保持自适应宽度约束以面向 V2.0 Android。

---

## 4. 数据模型与业务规则（NON-NEGOTIABLE）

### 4.1 SQLite Schema（`tasks` 与 `app_settings`）

`tasks` 表从 `schemaVersion = 1` 起包含以下字段。所有审计与通知时间戳统一使用 SQLite `INTEGER` 存储 **UTC 毫秒**，在 Drift 中使用 `integer()` 列并于映射边界转换。

| 字段 | 类型 | 约束与含义 |
| :--- | :--- | :--- |
| `id` | `TEXT NOT NULL PRIMARY KEY` | 客户端生成的 UUIDv7，禁止使用自增主键 |
| `title` | `TEXT NOT NULL` | 标题去除首尾空白后不得为空 |
| `note` | `TEXT NULL` | 可选备注 |
| `parent_id` | `TEXT NULL` | 指向 `tasks.id`，允许为空，**严禁** `ON DELETE CASCADE` |
| `granularity` | `INTEGER NOT NULL` | `1 = DAY`、`2 = WEEK`、`3 = MONTH`、`4 = YEAR`，创建后不可修改 |
| `period_key` | `TEXT NOT NULL` | 当前周期，必须与粒度匹配 |
| `original_period_key` | `TEXT NOT NULL` | 首次创建时的周期，顺延时永不修改 |
| `defer_count` | `INTEGER NOT NULL DEFAULT 0` | 仅计显式向后顺延次数，不得为负 |
| `start_minute`、`end_minute` | `INTEGER NULL` | 仅日任务可非空，须同空或同有值；起点 `0..1439`、终点 `1..1440` 且 `end_minute > start_minute`；禁止用 `"HH:mm"` 字符串存储 |
| `remind_offset_minutes` | `INTEGER NULL` | 仅已排期日任务可设置；非负整数，`0` 表示准点，`NULL` 表示不提醒 |
| `notified_at` | `INTEGER NULL` | 本地已成功提交系统通知的 UTC 毫秒时间戳，用于重启去重，不参与备份与同步 |
| `status` | `INTEGER NOT NULL DEFAULT 0` | `0 = TODO`、`1 = DONE`、`2 = CANCELLED` |
| `sort_order` | `REAL NOT NULL DEFAULT 0.0` | 同粒度同周期内排序权值；中值插入，精度不足时在事务中重排 |
| `created_at`、`updated_at` | `INTEGER NOT NULL` | 创建时间与最近业务变更时间（UTC 毫秒） |
| `completed_at` | `INTEGER NULL` | 进入 `DONE` 时写入实际完成时间，离开 `DONE` 时清空 |
| `deleted_at` | `INTEGER NULL` | 软删除时间，存活任务为 `NULL` |

- 每个数据库连接必须启用 SQLite 外键检查（`PRAGMA foreign_keys = ON`）。单表可表达的条件由 SQLite `CHECK` 约束与 Repository 校验双重保障。
- 普通业务查询必须过滤 `deleted_at IS NULL`；JSON 备份等专用导出可读取软删除记录。
- 仅写入本地 `notified_at` 时**绝不**更新业务字段 `updated_at`。

`app_settings` 表使用 `key TEXT NOT NULL PRIMARY KEY` 与 `value INTEGER NOT NULL` 存储布尔设置（`0` 关闭、`1` 开启），缺失键由 `SettingsRepository` 提供默认值：

| 键 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `day_view_enabled` | `1`（开启） | 日视图可见性开关 |
| `week_view_enabled` | `1`（开启） | 周视图可见性开关 |
| `month_view_enabled` | `1`（开启） | 月视图可见性开关 |
| `year_view_enabled` | `1`（开启） | 年视图可见性开关 |
| `day_timeline_enabled` | `1`（开启） | 日视图右侧时间轴开关 |
| `launch_at_startup_enabled` | `0`（关闭） | Windows 开机静默自启开关 |
| `ask_before_close` | `1`（开启） | 关闭窗口前是否弹窗询问（关闭时依 `close_to_tray` 自动执行） |
| `close_to_tray` | `1`（开启） | 不再询问时的默认关闭动作（`1` 最小化到托盘、`0` 直接退出） |

- **视图开关不变量：** `day_view_enabled`、`week_view_enabled`、`month_view_enabled`、`year_view_enabled` 均可独立开关，但**至少必须保留 1 个时间尺度视图处于开启状态**。`SettingsRepository` 须拒绝关闭最后一个已开启的时间视图，设置页 UI 须同步禁用该项关闭操作并给出提示。

### 4.2 周期、关联与任务状态

`period_key` 与 `original_period_key` 按系统本地日历计算，解析时严格校验实际日期与 ISO 周数：

| 粒度 | 格式 | 示例 |
| :--- | :--- | :--- |
| DAY | `YYYY-MM-DD` | `2026-11-30` |
| WEEK | `YYYY-Www`（周一开始，年份为 ISO 周年） | `2026-W49` |
| MONTH | `YYYY-MM` | `2026-11` |
| YEAR | `YYYY` | `2026` |

- **挂载与重挂（严格偏序森林）：** 任意粒度任务均可作为根节点（`parent_id = NULL`）。绑定父任务时，父任务必须存在、未软删除且满足 `parent.granularity > child.granularity`（允许跨级与跨周期关联，如 `DAY → YEAR`、`DAY → MONTH`、`WEEK → YEAR`）。严格偏序天然保证无环。**禁止进度回算：** 子任务增删或状态变化绝不自动修改父任务状态，UI 不渲染父任务百分比进度条；关联树仅用于归因与复盘。
- **父任务安全删除（单事务）：** 删除父任务前提示将解除存活直接子任务的挂载。用户确认后，在同一事务中将这些存活直接子节点的 `parent_id` 置为 `NULL` 并更新其 `updated_at`，再写入父任务的 `deleted_at` 与 `updated_at`。子节点及其下级关系保留。所有任务删除均为软删除。
- **逾期与顺延：** 任务当前周期结束后仍为 `TODO` 的保留在原周期并标红，跨零点绝不自动改写 `period_key`。显式顺延目标须为同粒度更晚周期，更新 `period_key`、`defer_count += 1`，保留 `original_period_key` 与父关联，并按第 6 节清空 `notified_at`。
- **补签与取消：** 补签置 `status = DONE` 并记录 `completed_at`，保留原周期且不增加 `defer_count`。取消置 `status = CANCELLED`，不再计入逾期提醒与后台通知。
- **复制任务：** 可复制至指定同粒度周期（如明天、下周或选定日期所在周期）。继承 `title`、`note`、`granularity`、有效 `parent_id`、`start_minute`、`end_minute`、`remind_offset_minutes`。生成新 UUIDv7，将 `period_key` 与 `original_period_key` 均设为目标周期，重置 `status = TODO`、`defer_count = 0`、`notified_at = completed_at = deleted_at = NULL`，生成新的 `created_at`、`updated_at` 与目标周期 `sort_order`。

### 4.3 JSON 备份与恢复（Slice 5）

- 顶层为版本化 JSON 对象：`{ "format_version": 1, "tasks": [...] }`。导出任务表业务字段（含软删除记录，保留原 ID 与审计时间），不携带 `notified_at` 与 `app_settings`。文件保存与选择通过 `file_selector` 原生文件对话框完成。
- 仅当 `tasks` 表完全为空（包含检查是否存在软删除记录）时允许恢复。在同一事务内完成空库检查、格式版本与字段校验、关系校验及写入；恢复保留原 ID，并将 `notified_at` 初始化为空。
- **外键写入顺序：** 开启外键检查下，恢复写入前必须将已校验记录按 `granularity DESC`（`YEAR → MONTH → WEEK → DAY`）排序后再批量插入，保证父记录必先于子记录落库。
- 重复 ID、未知版本、非法字段、缺失父节点或违反粒度偏序时整批回滚并提示具体原因。存活任务不得指向软删除父节点；已软删除任务可保留对仍存在的历史父记录（含同样已软删除者）的引用。

---

## 5. Linear UI 设计系统与反 Material 红线

### 5.1 严禁项、排版与快捷键

- **禁止 Material 阴影：** `Card`、`AppBar`、`Dialog`、`FloatingActionButton` 严禁使用 `elevation > 0`。层级仅靠背景色阶差与 `1px` 细边框区分。
- **禁止水波纹：** 全局 `ThemeData` 必须设置 `splashFactory: NoSplash.splashFactory`、`highlightColor: Colors.transparent`、`hoverColor: Colors.transparent`。自定义悬停使用 `MouseRegion` + `100ms–120ms` 背景色过渡。
- **禁止硬编码颜色与圆角：** Widget 代码中严禁出现 `Colors.*` 或 `Color(0xFF...)`，所有颜色、圆角和边框宽度必须来自 `Theme.of(context).extension<AppTokens>()!`。
- **禁止 M3 大圆角与宽松间距：** 严禁使用 `16px+` 大圆角卡片和宽松移动端间距。圆角严格限定：徽章/复选框 `4px`、按钮/列表项/时间块 `6px`、弹窗/抽屉 `8px`。间距遵循 `4 / 8 / 12 / 16 / 24px` 网格。
- **排版与中文字体栈：** 视图标题 `16px / w600`，分区标题 `12px / w600` 并适当增加字距（拉丁文字可用大写），任务标题 `13px–14px / w400–w500`，徽章与时间戳 `11px–12px`。Windows 默认字体栈：西文与数字优先 `Segoe UI`（或内置 `Inter`），中文回退 `Microsoft YaHei UI`。所有日期、时间轴刻度、逾期天数和顺延次数必须启用 `fontFeatures: [FontFeature.tabularFigures()]`。
- **窗口内快捷键：** Shell 层通过 `Shortcuts` / `Actions` 提供窗口内快捷操作（不注册系统全局热键）：`Ctrl+N` 快速新增、`Ctrl+T` 回到今天/当前周期、`Alt+←` / `Alt+→` 切换上一/下一周期、`Esc` 关闭抽屉或弹窗。

### 5.2 Crisp Light 默认色板

| AppTokens | 色值 | 用途 |
| :--- | :--- | :--- |
| `bgCanvas` | `#F9FAFB` | 导航、底板 |
| `bgSurface` | `#FFFFFF` | 主面板、清单、时间轴 |
| `bgHover` | `#F3F4F6` | 悬停背景、次级按钮 |
| `bgSelected` | `#EEF2FF` | 选中态极淡背景 |
| `borderSubtle` | `#E5E7EB` | 分割线、整点线 |
| `borderStrong` | `#D1D5DB` | 输入框聚焦、时间块边框 |
| `textPrimary` | `#111827` | 主标题、正文 |
| `textSecondary` | `#6B7280` | 元数据、时间刻度 |
| `textMuted` | `#9CA3AF` | 占位符、已完成或已隐藏节点 |
| `accentPrimary` | `#4F46E5` | 当前时间线、主操作按钮、激活导航 |
| `semanticOverdue` | `#DC2626` | 逾期文字、顺延角标 |
| `semanticOverdueBg` | `#FEF2F2` | 逾期区域背景 |
| `semanticDone` | `#16A34A` | 完成勾选态 |

### 5.3 布局、日历形态与视图开关

- **主壳层：** 左侧固定 `56px` 或 `64px` 极窄导航栏 + 右侧全宽工作区。左导航仅展示当前开启的时间视图入口（日/周/月/年）+ 目标树总览 + 设置。
- **默认启动页与四视图独立开关：** 四层视图均可独立开关且至少保留 1 个开启。应用启动时自动进入最细粒度的已开启视图（优先级 `日 → 周 → 月 → 年`；默认日视图开启即进入日视图）。若在设置中关闭当前所在视图，自动切换至最细已开启视图。隐藏视图只影响左导航与日视图参考栏，不改动任务、关联与既有提醒；关联树抽屉与目标树总览仍展示全部存活节点，前置 `[颗粒度 · 周期]` 徽章，所属视图已隐藏的节点置灰并附加「视图已隐藏」标签，且支持重新挂载。
- **统一顶部日期导航栏：** 所有时间尺度视图共享顶部导航，提供 `<` / `今天（本周/本月/今年）` / `>` 按钮，以及点击日期标题弹出的轻量迷你月历/周期选择器。
- **日视图：**
  - **左栏：** 可折叠上层参考栏（宽 `240px`，仅展示当前开启的周/月/年上层任务，支持将日任务拖至上层任务建立关联）。
  - **中栏：** 快速输入框 + 当日任务清单 + 底部默认折叠的「近期逾期」提醒条。展开后默认仅显示**最近 3 天**（`[today - 3d, today - 1d]`）未完成日任务并按日期倒序分组；若存在更早历史未完成日任务，底部提供「查看更多」按钮，每次点击按 7 天有效窗口渐进展开直至全部加载；折叠角标显示近期逾期数量，存在更早历史任务时附带 `+` 提示。
  - **右栏（可选时间轴）：** 覆盖 `00:00–24:00`（默认滚动至 `08:00`，`end_minute = 1440` 显示为 `24:00`）。中栏始终展示所选日全部任务，通过分组与细分割线将「未设置时间」与「时间轴已排期」清晰区隔（已排期任务保留时间徽章；关闭时间轴时排期数据不丢失）。支持将无时间任务拖入排期（**默认时长 30 分钟**）、**在时间轴空白处单击（创建 30 分钟块）或垂直拖拽框选直接新建已排期任务**、上下边拖拽缩放（15 分钟吸附，最小 15 分钟）、拖回无时间清单或右键取消排期、重叠时间块并排排版。
- **周视图：** 顶部紧凑区域展示本周任务（`WEEK`），下方为周一至周日 7 列分栏看板（展示每日任务并支持快捷新增；点击日期标题跳转日视图，若日视图已隐藏则打开当日明细面板）。
- **月视图：** 顶部/左侧展示本月任务（`MONTH`），主体为经典 7 列月历网格（格内展示当日任务摘要条/计数并支持格内快捷新建；点击日期进入日视图，若日视图已隐藏则打开当日明细面板）。
- **年视图：** 顶部展示年度目标（`YEAR`），主体为 4×3 的 12 个月卡片网格（展示各月 `MONTH` 任务摘要；点击月份跳转月视图，若月视图已隐藏则打开当月明细面板）。
- **关联树抽屉：** 点击任意任务的树状图标后，从窗口右侧滑出 `360px–420px` 抽屉，使用 `1px` 左边框，无重阴影。

---

## 6. Windows 桌面生命周期与后台提醒

- **单实例防多开：** 在 `windows/runner/main.cpp` 中使用 Win32 命名 `CreateMutexW` 防止重复启动；检测到已有实例（含驻留托盘状态）时，唤醒并前置已有主窗口后立即退出新进程。
- **关闭窗口策略与托盘：** 点击主窗口关闭（或 `Alt+F4`）时支持三种可配置策略：**每次询问（默认）**、**最小化到托盘**、**直接退出**。确认弹窗支持勾选「后续不再询问」持久化选择，并可在「设置 → 桌面与后台」随时修改；弹窗触发前先唤醒并聚焦主窗口以兼容最小化状态关闭。托盘可用时支持隐藏、点击恢复主窗口与右键「退出」，托盘不可用时禁止隐式隐藏并提示退出或保留窗口。退出时停止后台定时器与任务并释放资源。
- **零闪窗静默自启：** 用户启用开机自启后注册带 `--minimized` 参数的启动项，并配合 `windows/runner/flutter_window.cpp` 启动隐藏改造。收到 `--minimized` 时，应用从启动到驻留托盘全程保持隐藏、无白窗闪烁且不抢占焦点；若托盘初始化失败则显示主窗口兜底。
- **提醒扫描与跨午夜支持：** 后台每 30 秒串行扫描未删除、`status == TODO`、具有完整排期与提醒偏移且 `notified_at IS NULL` 的日任务。按「本地任务日期 + 开始分钟 − 提前偏移」计算触发时刻，候选范围必须覆盖跨午夜提前提醒（例如次日 `00:10` 的任务提前 `30` 分钟，应在前一日 `23:40` 触发）。
- **补发、去重与改期重置：** 扫描时仅发送触发时刻已到且排期尚未结束的提醒；应用启动与系统休眠恢复时主动执行一次扫描。通过 `local_notifier`（配置有效 AUMID）提交成功后回写 `notified_at`（回写前二次核对任务仍匹配本次排期，且不更新业务 `updated_at`），失败留待后续重试。修改周期、开始时间或提醒偏移时，在同一事务中清空 `notified_at`；取消排期时同时清空起止分钟与 `remind_offset_minutes`。

---

## 7. 切片交付与工程纪律

严格按用户指定的单一切片推进，独立验收，禁止提前实现后续功能或顺手重构无关文件。

| 切片 | 交付内容 |
| :--- | :--- |
| Slice 1 | Flutter Windows 工程底座、版本锁定、`AppTokens`、Linear `ThemeData` 与中文字体栈、极窄左导航壳层、窗口管理、最小托盘（关闭隐藏/恢复/退出）、Win32 单实例锁与零闪窗 runner 改造 |
| Slice 2 | Drift Schema 与初始快照、Repository 实现（含四视图至少保留一个校验）、周期解析、关联树、任务状态与逾期/顺延/复制算法及完整单元与仓储测试 |
| Slice 3 | 日视图左栏与中栏、统一顶部日期导航与迷你月历、任务增删改查、拖拽关联、3 天默认 + 渐进展开逾期处理、安全删除父任务与复制；共用编辑器支持直接创建上层参考任务 |
| Slice 4 | 日视图右侧时间轴、无时间任务拖入（默认 30 分钟）、空白处单击/框选新建、15 分钟吸附与上下边缩放、重叠并排排版、时间轴开关与碰撞算法单测 |
| Slice 5 | 周（7 日分栏）/ 月（7 列月历网格）/ 年（12 月卡片）工作区、关联树右侧抽屉、目标树总览、四视图独立开关（含隐藏视图点击明细面板兜底）及基于 `file_selector` 的 JSON 备份恢复 |
| Slice 6 | 开机静默自启（`--minimized` 端到端）、30 秒后台提醒轮询（跨午夜/补发/去重/改期重置）、Windows 打包与安装验收 |

- **先计划再编码：** 修改超过 2 个文件或设计复杂交互前，先列出拟变更文件与核心数据结构，获确认后再编码。单个 Flutter Widget 文件原则上不超过 250 行。
- **分级验证（2026-12-17 用户确认）：**
  - 日常修改先运行 `dart analyze --fatal-infos` 与受影响的 `flutter test --no-pub <测试文件>`，失败后先复测相关用例。改动 `domain/services/` 或 `core/utils/` 必须补充或更新单测。Drift 改表先运行 `dart run build_runner build --delete-conflicting-outputs`。Go 日常修改运行相关包的测试。仅改文档或工具时检查对应内容、脚本及受影响流程。
  - 每片交给用户验收前，对最终代码集中执行一次第 9 节的阶段门禁。中间迭代复用增量缓存，验收反馈引起代码变化后重新验证新候选。模拟器、手工跨端恢复及性能抽查按触控、迁移、备份、同步和渲染等实际风险安排。
  - 保留完整本地日志，默认只回传结果、耗时和失败摘要。接手时按需读当前切片及差异，复用同一份代码、配置和工具链已有的验证记录。
- **数据库迁移纪律：** 保存初始 Schema 快照；变更已发布 Schema 时递增 `schemaVersion`、编写迁移并测试旧库升级后数据与关联完整性。
- **关键回归覆盖：** 跨年 ISO 周、排期起止成对校验、四视图至少保留一个开启校验、删除父任务事务解绑、3 天渐进逾期窗口、复制与顺延、`notified_at` 不污染 `updated_at`、空库恢复按粒度降序写入以及无效备份整批回滚。
- **Windows 验收：** 新增或升级 Windows 插件、修改 runner 或准备发布时执行 `flutter build windows --release`；发布前实测托盘恢复与退出、单实例防多开、自启开关、`--minimized` 无闪窗、跨午夜提醒、改期二次提醒、重启去重与休眠恢复。
- **明确阻塞：** 遇到无法解决的编译冲突、平台限制或需求歧义时立即停下说明阻塞点、影响与备选方案；严禁隐式删减需求、硬编码假数据或注释失败测试。


## 8. 其它要求
- 将开发计划保存到`开发计划.md`
- 需要生成系统的对外使用文档保存到`对外使用文档.md`
- 若exe有修改，需要重新编译，此外，要在根目录放置exe文件或快捷方式

---

## 9. V2.0+ 增量约定、发版门禁与交接纪律

以下规则适用于当前 `main` / `v2`（已推进至 `v2.0.7`），所有后续接手模型必须严格遵守：

- **UI 组件包约定：** 业务代码统一导入 `package:material_ui/material_ui.dart`（而非 `package:flutter/material.dart`），并继续遵守单 Widget 文件 `≤ 250` 行、零硬编码 `Colors.*`/`Color(0x...)`、零 Material 阴影/水波纹红线。
- **阶段门禁：** 功能或修复交付验收前，校验锁文件，执行 `dart analyze --fatal-infos`、`flutter test --no-pub` 全量回归和本地 `flutter build windows --release`。涉及 Android 或双端共享行为时同时构建并核验 Android 预览包。涉及 `server/` 时执行 `go vet ./...` 和 `go test -race ./...`。V3 按[本地验证入口](V3.0开发计划.md#本地分级验证)使用隔离服务及预览包。
- **先本地验收，后打包发版（强约定）：** 用户确认验收后才可提交该片。经明确授权发版后再升版本、更新发布文档、打包、打标签和推送。正式发版须执行以下全部检查。
- **发版必检清单：**
  1. 同步更新四处版本号与文档：`pubspec.yaml`（`version: x.y.z+N`）、`lib/core/config/app_version.dart`（`defaultVersion`）、`installer/plantree.iss`（`MyAppVersion`，**必须保留 UTF-8 BOM `EF BB BF`**，否则 Inno Setup 中文向导乱码）以及 **`README.md`（中英文下载文件名、SHA-256 命令与版本历史）**；如涉及面向用户的新功能同步更新 `对外使用文档.md`。
  2. 门禁：`dart analyze --fatal-infos`（0 issues）+ `flutter test --no-pub`（全通过，且不得在测试期弹出桌面控制台窗口）；若改动 `server/`，同步通过 `go vet ./...` 与 `go test -race ./...`。
  3. 打包产物（输出至 `dist/`）：通过 `scripts\package_release.ps1` 生成 `PlanTree-vX.Y.Z-windows-x64-setup.exe` 与 `PlanTree-vX.Y.Z-windows-x64-portable.zip`；通过 `flutter build apk --release --no-pub --dart-define=PLANTREE_VERSION=X.Y.Z` 生成正式签名 APK 并复制为 `dist\PlanTree-vX.Y.Z-android-universal.apk`，使用 `apksigner verify --verbose` 校验通过（禁止发布未签名 APK，否则 Android 安装报错 `packageinfo is null`）；生成覆盖全部三个产物的 `dist\SHA256SUMS.txt`。
  4. 提交流程：恢复构建可能改写的 CRLF 插件注册文件（`windows/flutter/generated_plugin_registrant.cc`、`generated_plugins.cmake`），显式 `git add` 目标文件（严禁提交本地密钥、凭据、`.env`、`android/key.properties` 等），推送 `main`、`v2` 与 `vX.Y.Z` 标签。
- **关键已落地的安全与平台不变量（勿回退）：**
  - **加密记住密码：** `sync_profile.json` 仅保存布尔偏好 `remember_password`，密码本体仅存入 `flutter_secure_storage`（按 `server + identifier` 哈希隔离）；取消勾选登录、修改密码与邮箱重置密码时必须清除对应已保存密码。
  - **幂等数据库迁移（`schemaVersion = 4`）：** `app_database.dart` 的 `v2 → v3` 与 `v3 → v4` 迁移须检测列和表是否存在。添加色标列后再重建同步触发器，并保留原待发队列。`sync_capture.dart` 使用 `DROP TRIGGER IF EXISTS` 支持重复升级。
  - **Windows 原生无窗更新与桌面便笺：** 自动更新通过 `com.plantree.app/window_host` 的 `launchHiddenUpdater`（`CreateProcessW` + `CREATE_NO_WINDOW` + `SW_HIDE`）无窗启动 `apply_update.ps1`；独立桌面便笺（`windows/runner/desktop_note_window.cpp`）须保留对 `WM_NCCALCSIZE`、`WM_NCACTIVATE`、`WM_NCPAINT` 的拦截与 `SWP_FRAMECHANGED`，避免灰边闪动。
  - **本机构建提示：** 本地正式 Android 签名通过被 `.gitignore` 忽略的 `android/key.properties` 读取仓库外 keystore；若本机同时运行已安装的 PlanTree，打包前仅停止 `build\` 下的调试进程并使用 `scripts\package_release.ps1 -SkipBuild`。

## 10. V3 开发分支

- `feat/v3-planning` 依照[核心产品设计](核心产品设计.md)和[V3 开发计划](V3.0开发计划.md)逐片交付。以[开发计划](开发计划.md)顶部记录为准。第 7、9 节的工程与验收纪律继续生效。
- P1 只运行独立双树原型。样例操作仅存内存，用户指定的 V2 备份只读。保留正式入口、数据、账号和提醒。原型验收后再进入 P2 数据迁移。
- 任务身份与展示节点身份分离。时间容器不充当任务。长期目标不增加第五种日历粒度。旧数据不得伪造中间轨迹。改变图形布局不改变业务数据。
- 客户端、Go 服务与备份的变更分别按对应阶段迁移，覆盖旧数据、待发队列、幂等重试与回滚。未明确授权不触碰生产实例。
