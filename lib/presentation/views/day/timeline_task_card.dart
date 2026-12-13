import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/defer_badge.dart';
import '../../widgets/linear_action_target.dart';
import '../../widgets/task_color_mark.dart';

class TimelineTaskCard extends StatefulWidget {
  const TimelineTaskCard({
    super.key,
    required this.task,
    required this.isOverdue,
    required this.rangeText,
    required this.isMicro,
    required this.isSingleLine,
    required this.allowDirectDrag,
    required this.onOpenTree,
  });

  final TaskItem task;
  final bool isOverdue;
  final String rangeText;
  final bool isMicro, isSingleLine, allowDirectDrag;
  final VoidCallback? onOpenTree;

  @override
  State<TimelineTaskCard> createState() => _TimelineTaskCardState();
}

class _TimelineTaskCardState extends State<TimelineTaskCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TaskItem task = widget.task;
    final bool muted = task.isDone || task.isCancelled;
    final bool overdue = widget.isOverdue;
    final String description = <String>[
      task.title,
      widget.rangeText,
      if (task.color != null) '色标：${taskColorName(task.color)}',
      if (overdue) '逾期',
      if (task.isDone) '已完成',
      if (task.isCancelled) '已取消',
      if (task.deferCount > 0) '顺延 ${task.deferCount} 次',
    ].join('，');
    final Color stripe = task.color == null
        ? tokens.textMuted
        : tokens.taskColor(task.color!);
    final Color outline = overdue
        ? tokens.semanticOverdue
        : (_hovered ? tokens.accentPrimary : tokens.borderStrong);
    final Color surface = _hovered
        ? tokens.bgSelected
        : (muted ? tokens.bgCanvas : tokens.bgSurface);
    final double radius = widget.isMicro ? tokens.radiusSm : tokens.radiusMd;
    return Tooltip(
      message: description,
      waitDuration: const Duration(milliseconds: 300),
      excludeFromSemantics: true,
      child: Semantics(
        label: description,
        child: MouseRegion(
          cursor: widget.allowDirectDrag
              ? SystemMouseCursors.grab
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            decoration: BoxDecoration(
              color: widget.isMicro ? outline : surface,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: outline, width: tokens.borderWidth),
            ),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints area) {
                final Widget mark = SizedBox(
                  width: 3,
                  height: double.infinity,
                  child: ColoredBox(
                    key: ValueKey<String>('timeline_stripe_${task.id}'),
                    color: stripe,
                  ),
                );
                if (widget.isMicro || area.maxWidth < 28) {
                  return Align(alignment: Alignment.centerLeft, child: mark);
                }
                final double inset = area.maxWidth < 100
                    ? tokens.space1
                    : tokens.space2;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    mark,
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: inset),
                        child: LayoutBuilder(builder: _buildContent),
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

  Widget _buildContent(BuildContext context, BoxConstraints area) {
    final TaskItem task = widget.task;
    final AppTokens tokens = context.tokens;
    final TextTheme text = Theme.of(context).textTheme;
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final bool muted = task.isDone || task.isCancelled;
    final double em = scaler.scale(11);
    final bool single = widget.isSingleLine || area.maxHeight < em * 3;
    final double gap = tokens.space1;
    final bool showTree =
        widget.onOpenTree != null && area.maxWidth >= em * 4 + gap + 16;
    final double titleReserve = em * 4 + (showTree ? gap + 16 : 0);
    final double metadataWidth =
        area.maxWidth - (single ? titleReserve + gap : 0);
    final TextStyle timeStyle = AppTheme.tabular(
      text.labelSmall!.copyWith(
        fontSize: 11,
        height: 1.15,
        color: tokens.textSecondary,
      ),
    );
    // Narrow overlaps retain the title. Never show a partial time range.
    final double timeWidth = TextPainter.computeWidth(
      text: TextSpan(text: widget.rangeText, style: timeStyle),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    ).ceilToDouble();
    final bool showTime = metadataWidth >= timeWidth;
    final double badgeSpace = metadataWidth - (showTime ? timeWidth + gap : 0);
    final double badgeWidth =
        DeferBadge.iconSize + gap * 3 + task.deferCount.toString().length * em;
    final bool showDefer = task.deferCount > 0 && badgeSpace >= badgeWidth;
    final bool wrapDefer =
        !single &&
        task.deferCount > 0 &&
        !showDefer &&
        area.maxHeight >= em * 5 &&
        area.maxWidth >= badgeWidth;
    final Widget title = Expanded(
      child: ExcludeSemantics(
        child: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: (single ? text.labelSmall! : text.bodySmall!).copyWith(
            fontWeight: FontWeight.w600,
            height: single ? 1.0 : 1.25,
            color: widget.isOverdue
                ? tokens.semanticOverdue
                : (muted ? tokens.textMuted : tokens.textPrimary),
            decoration: muted
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        ),
      ),
    );
    final List<Widget> metadata = <Widget>[
      if (showTime) Text(widget.rangeText, maxLines: 1, style: timeStyle),
      if (showTime && showDefer) SizedBox(width: gap),
      if (showDefer) DeferBadge(count: task.deferCount),
    ];
    final Widget heading = Row(
      children: <Widget>[
        title,
        if (single && metadata.isNotEmpty) ...<Widget>[
          SizedBox(width: gap),
          ExcludeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: metadata),
          ),
        ],
        if (showTree) ...<Widget>[
          SizedBox(width: gap),
          Tooltip(
            message: '查看关联树',
            child: LinearActionTarget(
              key: ValueKey<String>('timeline_tree_${task.id}'),
              onTap: widget.onOpenTree,
              child: SizedBox.square(
                dimension: 16,
                child: Icon(
                  Icons.account_tree_outlined,
                  size: 12,
                  color: _hovered ? tokens.accentPrimary : tokens.textMuted,
                ),
              ),
            ),
          ),
        ],
      ],
    );
    if (single) return heading;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.space1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Flexible(child: heading),
          if (metadata.isNotEmpty)
            Flexible(
              child: ExcludeSemantics(child: Row(children: metadata)),
            ),
          if (wrapDefer)
            Flexible(
              child: ExcludeSemantics(
                child: DeferBadge(count: task.deferCount),
              ),
            ),
        ],
      ),
    );
  }
}
