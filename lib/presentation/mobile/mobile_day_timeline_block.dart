part of 'mobile_day_timeline.dart';

class _TimelineBlock extends StatelessWidget {
  const _TimelineBlock({
    required this.task,
    required this.overdue,
    required this.selected,
    required this.onSelect,
    required this.onHold,
    required this.onMove,
    required this.onFinish,
  });

  final TaskItem task;
  final bool selected;
  final bool overdue;
  final VoidCallback onSelect, onFinish;
  final ValueChanged<LongPressStartDetails> onHold;
  final ValueChanged<double> onMove;
  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String range = PeriodFormatters.formatScheduleRange(
      task.startMinute!,
      task.endMinute!,
    );
    final taskColor = task.color;
    final String colorLabel = taskColor == null
        ? ''
        : '，色标：${taskColorName(taskColor)}';
    return Semantics(
      label:
          '${task.title}，$range，${task.status.label}$colorLabel${overdue ? '，逾期' : ''}',
      button: true,
      selected: selected,
      onTap: onSelect,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey<String>('mobile_timeline_block_${task.id}'),
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: onSelect,
        onLongPressStart: onHold,
        onLongPressMoveUpdate: (LongPressMoveUpdateDetails details) =>
            onMove(details.globalPosition.dy),
        onLongPressEnd: (_) => onFinish(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? tokens.bgSelected
                : (task.isTodo ? tokens.bgSurface : tokens.bgCanvas),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: selected
                  ? tokens.accentPrimary
                  : (overdue ? tokens.semanticOverdue : tokens.borderStrong),
              width: selected ? tokens.borderWidth * 2 : tokens.borderWidth,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final type = Theme.of(context).textTheme;
                final Color mark = taskColor == null
                    ? tokens.textMuted
                    : tokens.taskColor(taskColor);
                final double em = MediaQuery.textScalerOf(context).scale(12);
                if (bounds.maxWidth < em * 2) {
                  return Center(
                    child: SizedBox(
                      width: 3,
                      height: bounds.maxHeight - tokens.borderWidth * 4,
                      child: ColoredBox(color: mark),
                    ),
                  );
                }
                final stack = bounds.maxHeight >= em * 2.8;
                final rangeFits = bounds.maxWidth >= em * 7 + tokens.space4;
                final showTime = bounds.maxWidth >= em * 3.5 + tokens.space4;
                final titleLines =
                    (bounds.maxHeight / (em * 1.35)).floor() -
                    (showTime ? 1 : 0);
                final title = Text(
                  task.title,
                  maxLines: stack ? titleLines.clamp(1, 3) : 1,
                  overflow: TextOverflow.ellipsis,
                  style: type.bodySmall?.copyWith(
                    color: overdue
                        ? tokens.semanticOverdue
                        : (task.isTodo
                              ? tokens.textPrimary
                              : tokens.textSecondary),
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    decoration: task.isTodo ? null : TextDecoration.lineThrough,
                  ),
                );
                final time = Text(
                  rangeFits
                      ? range
                      : MinuteUtils.formatMinuteOfDay(task.startMinute!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.tabular(type.labelSmall!)
                      .copyWith(height: 1.1, color: tokens.textSecondary),
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        left: tokens.borderWidth * 2,
                        top: tokens.space1,
                        bottom: tokens.space1,
                      ),
                      child: SizedBox(width: 3, child: ColoredBox(color: mark)),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space2,
                        ),
                        child: stack
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(child: title),
                                  if (showTime) time,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: title),
                                  if (bounds.maxWidth >= em * 15) ...[
                                    SizedBox(width: tokens.space1),
                                    Flexible(child: time),
                                  ],
                                ],
                              ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
