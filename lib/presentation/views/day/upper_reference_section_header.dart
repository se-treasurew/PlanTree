import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../providers/day_view_providers.dart';
import '../../widgets/linear_action_target.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_range_tooltip.dart';
import '../../widgets/task_drag_data.dart';

/// Collapsible section header for Week / Month / Year groups inside Day View's
/// left reference sidebar, with tabular count badge and drag-over auto-expand.
class UpperReferenceSectionHeader extends StatefulWidget {
  const UpperReferenceSectionHeader({
    super.key,
    required this.section,
    required this.isCollapsed,
    required this.onAdd,
    this.isCurrentPeriod = true,
    this.onToggle,
    this.onExpandForDrag,
  });

  final UpperReferenceSection section;
  final bool isCollapsed;
  final bool isCurrentPeriod;
  final VoidCallback onAdd;
  final VoidCallback? onToggle;
  final VoidCallback? onExpandForDrag;

  @override
  State<UpperReferenceSectionHeader> createState() =>
      _UpperReferenceSectionHeaderState();
}

class _UpperReferenceSectionHeaderState
    extends State<UpperReferenceSectionHeader> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final UpperReferenceSection section = widget.section;
    final bool highlightCount = widget.isCollapsed && section.tasks.isNotEmpty;

    return DragTarget<TaskDragData>(
      onWillAcceptWithDetails: (DragTargetDetails<TaskDragData> details) {
        if (widget.isCollapsed &&
            details.data.task.granularity == Granularity.day &&
            widget.onExpandForDrag != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && widget.isCollapsed) {
              widget.onExpandForDrag?.call();
            }
          });
        }
        return false;
      },
      builder: (BuildContext _, _, _) {
        return Row(
          children: <Widget>[
            Expanded(
              child: MouseRegion(
                cursor: widget.onToggle != null
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: LinearActionTarget(
                  key: ValueKey<String>(
                    'toggle_upper_section_${section.granularity.name}',
                  ),
                  onTap: widget.onToggle,
                  child: AnimatedContainer(
                    duration: tokens.hoverDuration,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _hovered ? tokens.bgHover : tokens.bgCanvas,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          widget.isCollapsed
                              ? Icons.keyboard_arrow_right
                              : Icons.keyboard_arrow_down,
                          size: 14,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: PeriodRangeTooltip(
                            granularity: section.granularity,
                            periodKey: section.periodKey,
                            child: Text(
                              PeriodFormatters.formatGranularitySectionTitle(
                                section.granularity,
                                section.periodKey,
                                isCurrentPeriod: widget.isCurrentPeriod,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.tabular(textTheme.titleSmall!),
                            ),
                          ),
                        ),
                        SizedBox(width: tokens.space1),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: highlightCount
                                ? tokens.bgSelected
                                : tokens.bgHover,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSm,
                            ),
                          ),
                          child: Text(
                            '${section.tasks.length}',
                            style: AppTheme.tabular(
                              textTheme.labelSmall!.copyWith(
                                fontSize: 10.5,
                                color: highlightCount
                                    ? tokens.accentPrimary
                                    : tokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(width: tokens.space1),
            LinearSurfaceButton(
              key: ValueKey<String>('add_upper_${section.granularity.name}'),
              icon: Icons.add,
              compact: true,
              tooltip: '新建${section.granularity.label}任务',
              onTap: widget.onAdd,
            ),
          ],
        );
      },
    );
  }
}
