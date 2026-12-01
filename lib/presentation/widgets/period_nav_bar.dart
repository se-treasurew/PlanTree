import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import 'linear_surface_button.dart';
import 'period_current_pill.dart';

/// Shared top period navigation bar across time-scale views.
///
/// Provides optional sidebar toggle, clickable period title (opens mini
/// calendar/period picker), `< / 今天 / >` controls, and `+ 新建任务` trigger.
class PeriodNavBar extends StatefulWidget {
  const PeriodNavBar({
    super.key,
    required this.periodTitle,
    required this.todayLabel,
    required this.onPrevious,
    required this.onToday,
    required this.onNext,
    required this.onPickPeriod,
    required this.onCreateTask,
    this.showSidebarToggle = false,
    this.isSidebarCollapsed = false,
    this.onToggleSidebar,
    this.isViewingCurrentPeriod = false,
    this.subtitleBadge,
    this.subtitleBadgeVisible = true,
    this.trailingActions = const <Widget>[],
  });

  final String periodTitle;
  final String todayLabel;
  final VoidCallback onPrevious;
  final VoidCallback onToday;
  final VoidCallback onNext;
  final VoidCallback onPickPeriod;
  final VoidCallback onCreateTask;
  final bool showSidebarToggle;
  final bool isSidebarCollapsed;
  final VoidCallback? onToggleSidebar;
  final bool isViewingCurrentPeriod;
  final String? subtitleBadge;

  /// Hides the badge while retaining its size to keep navigation controls still.
  final bool subtitleBadgeVisible;
  final List<Widget> trailingActions;

  @override
  State<PeriodNavBar> createState() => _PeriodNavBarState();
}

class _PeriodNavBarState extends State<PeriodNavBar> {
  bool _titleHovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      height: 52,
      padding: EdgeInsets.symmetric(horizontal: tokens.space4),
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
          if (widget.showSidebarToggle) ...<Widget>[
            LinearSurfaceButton(
              key: const ValueKey<String>('toggle_reference_sidebar'),
              icon: widget.isSidebarCollapsed
                  ? Icons.view_sidebar_outlined
                  : Icons.view_sidebar,
              compact: true,
              isActive: !widget.isSidebarCollapsed,
              tooltip: widget.isSidebarCollapsed ? '展开上层参考栏' : '折叠上层参考栏',
              onTap: widget.onToggleSidebar,
            ),
            SizedBox(width: tokens.space3),
          ],
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _titleHovered = true),
            onExit: (_) => setState(() => _titleHovered = false),
            child: GestureDetector(
              key: const ValueKey<String>('period_picker_trigger'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPickPeriod,
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.space2,
                  vertical: tokens.space1,
                ),
                decoration: BoxDecoration(
                  color: _titleHovered ? tokens.bgHover : tokens.bgSurface,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.periodTitle,
                      key: const ValueKey<String>('workspace_title'),
                      style: AppTheme.tabular(textTheme.titleLarge!),
                    ),
                    SizedBox(width: tokens.space1),
                    Icon(
                      Icons.keyboard_arrow_down,
                      size: 16,
                      color: tokens.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.subtitleBadge != null) ...<Widget>[
            SizedBox(width: tokens.space2),
            Visibility(
              key: const ValueKey<String>('period_subtitle_badge'),
              visible: widget.subtitleBadgeVisible,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Container(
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
                  widget.subtitleBadge!,
                  style: AppTheme.tabular(textTheme.labelSmall!),
                ),
              ),
            ),
          ],
          SizedBox(width: tokens.space3),
          LinearSurfaceButton(
            key: const ValueKey<String>('nav_prev_period'),
            icon: Icons.chevron_left,
            compact: true,
            tooltip: '上一周期 (Alt+←)',
            onTap: widget.onPrevious,
          ),
          SizedBox(width: tokens.space1),
          PeriodCurrentPill(
            key: const ValueKey<String>('nav_today_period'),
            label: widget.todayLabel,
            isViewingCurrentPeriod: widget.isViewingCurrentPeriod,
            onTap: widget.onToday,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('nav_next_period'),
            icon: Icons.chevron_right,
            compact: true,
            tooltip: '下一周期 (Alt+→)',
            onTap: widget.onNext,
          ),
          const Spacer(),
          for (final Widget action in widget.trailingActions) ...<Widget>[
            action,
            SizedBox(width: tokens.space2),
          ],
          LinearSurfaceButton(
            key: const ValueKey<String>('create_task_button'),
            icon: Icons.add,
            label: '新建任务',
            isPrimary: true,
            onTap: widget.onCreateTask,
          ),
        ],
      ),
    );
  }
}
