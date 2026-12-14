import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../widgets/task_color_mark.dart';

class MobileCalendarGoals extends StatelessWidget {
  const MobileCalendarGoals({
    super.key,
    required this.granularity,
    required this.goals,
    required this.expanded,
    required this.onToggle,
  });

  final Granularity granularity;
  final List<TaskItem> goals;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final label = '${granularity.label}任务';
    final deferred = goals.where((task) => task.deferCount > 0).length;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space3,
        vertical: tokens.space2,
      ),
      child: Semantics(
        button: true,
        expanded: expanded,
        child: Material(
          color: tokens.bgSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            side: BorderSide(
              color: tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: InkWell(
            key: const ValueKey('mobile_calendar_goals'),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            onTap: onToggle,
            child: Container(
              constraints: BoxConstraints(minHeight: tokens.touchTargetMin),
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space3,
                vertical: tokens.space1,
              ),
              child: Row(
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: tokens.space1,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(label, style: type.titleSmall),
                        Text(
                          '${goals.length}',
                          style: AppTheme.tabular(type.bodySmall!)
                              .copyWith(color: tokens.textSecondary),
                        ),
                        if (deferred > 0)
                          Text(
                            '顺延 $deferred',
                            style: AppTheme.tabular(type.labelSmall!)
                                .copyWith(color: tokens.textSecondary),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(width: tokens.space2),
                  Expanded(
                    child: !expanded && goals.isNotEmpty
                        ? TaskColorText(
                            goals.first.title,
                            color: goals.first.color,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.bodySmall?.copyWith(
                              color: tokens.textSecondary,
                              decoration: goals.first.isTodo
                                  ? null
                                  : TextDecoration.lineThrough,
                            ),
                          )
                        : Text(
                            expanded ? '收起' : '暂无任务',
                            style: type.bodySmall?.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: tokens.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
