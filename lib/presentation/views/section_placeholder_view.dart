import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../providers/shell_navigation_provider.dart';
import '../widgets/desktop_status_panel.dart';

/// Slice 1 minimalist workspace frame for each navigation section.
/// Contains zero fake task data; upcoming slices replace these views in place.
class SectionPlaceholderView extends ConsumerWidget {
  const SectionPlaceholderView({super.key, required this.section});

  final AppSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DesktopLifecycleService lifecycle = ref.watch(
      desktopLifecycleServiceProvider,
    );
    final String? lastShortcut = ref.watch(lastShortcutActionProvider);

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _HeaderBar(
            title: section.title,
            lastShortcut: lastShortcut,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(tokens.space6),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'SLICE 1 · 桌面工程底座已就绪',
                        style: AppTheme.tabular(textTheme.titleSmall!),
                      ),
                      SizedBox(height: tokens.space2),
                      Text(
                        _descriptionFor(section),
                        style: textTheme.bodyMedium?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      SizedBox(height: tokens.space4),
                      DesktopStatusPanel(lifecycle: lifecycle),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _descriptionFor(AppSection section) {
    return switch (section) {
      AppSection.day =>
        '默认启动页。Slice 3 将交付顶部日期导航、左栏上层参考与中栏清单/近期逾期，Slice 4 接入右侧日时间轴。',
      AppSection.week =>
        '周工作区占位。Slice 5 将在此交付本周目标与周一至周日 7 列日历分栏看板。',
      AppSection.month =>
        '月工作区占位。Slice 5 将在此交付本月目标与经典 7 列月历网格。',
      AppSection.year =>
        '年工作区占位。Slice 5 将在此交付年度目标与 4×3 十二个月卡片视图。',
      AppSection.treeReview =>
        '目标树总览占位。Slice 5 将在此展示跨级任务归因复盘树与节点重挂能力。',
      AppSection.settings =>
        '设置页占位。后续切片将接入四视图独立开关、日时间轴开关、JSON 备份恢复及 Windows 开机静默自启。',
    };
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.title,
    required this.lastShortcut,
  });

  final String title;
  final String? lastShortcut;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      height: 52,
      padding: EdgeInsets.symmetric(horizontal: tokens.space6),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Text(
            title,
            key: const ValueKey<String>('workspace_title'),
            style: textTheme.titleLarge,
          ),
          SizedBox(width: tokens.space3),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space2,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: tokens.bgCanvas,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              'V1.0 Crisp Light',
              style: AppTheme.tabular(textTheme.labelSmall!),
            ),
          ),
          SizedBox(width: tokens.space4),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: lastShortcut != null
                  ? Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space2,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.bgSelected,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                      ),
                      child: Text(
                        '快捷键：$lastShortcut',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.tabular(
                          textTheme.labelSmall!.copyWith(
                            color: tokens.accentPrimary,
                          ),
                        ),
                      ),
                    )
                  : Text(
                      'Ctrl+N 新增 · Ctrl+T 今天 · Alt+←/→ 切周期 · Esc 关闭',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabular(
                        textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
