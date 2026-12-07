import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/task_color_mark.dart';

class TimelineTaskCard extends StatefulWidget {
  const TimelineTaskCard({
    super.key,
    required this.task,
    required this.rangeText,
    required this.isMicro,
    required this.isSingleLine,
    required this.allowDirectDrag,
    required this.onOpenTree,
  });

  final TaskItem task;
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
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.task;
    final bool isMicro = widget.isMicro;
    final bool isSingleLine = widget.isSingleLine;
    final bool muted = task.isDone || task.isCancelled;
    final String rangeText = widget.rangeText;
    final taskColor = task.color;
    final Widget colorStripe = Container(
      width: 3,
      color: taskColor == null
          ? (muted ? tokens.textMuted : tokens.accentPrimary)
          : tokens.taskColor(taskColor),
    );
    final Widget card = MouseRegion(
      cursor: widget.allowDirectDrag
          ? SystemMouseCursors.grab
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: tokens.hoverDuration,
        decoration: BoxDecoration(
          color: isMicro
              ? (muted
                    ? tokens.borderStrong
                    : (_hovered
                          ? tokens.accentPrimary
                          : tokens.accentPrimary.withValues(alpha: 0.78)))
              : (_hovered
                    ? tokens.bgSelected
                    : (muted ? tokens.bgCanvas : tokens.bgSurface)),
          borderRadius: BorderRadius.circular(
            isMicro ? tokens.radiusSm : tokens.radiusMd,
          ),
          border: isMicro
              ? null
              : Border.all(
                  color: _hovered ? tokens.accentPrimary : tokens.borderStrong,
                  width: tokens.borderWidth,
                ),
        ),
        child: isMicro
            ? (taskColor == null
                  ? const SizedBox.expand()
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: colorStripe,
                      ),
                    ))
            : ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusMd - 1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    colorStripe,
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.space2,
                          vertical: isSingleLine ? 0 : 4,
                        ),
                        child: isSingleLine
                            ? _buildSingleLineBody(
                                textTheme,
                                tokens,
                                muted,
                                rangeText,
                              )
                            : _buildMultiLineBody(
                                textTheme,
                                tokens,
                                muted,
                                rangeText,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
    return taskColor == null
        ? card
        : Semantics(label: '???${taskColorName(taskColor)}', child: card);
  }

  Widget _buildSingleLineBody(
    TextTheme textTheme,
    AppTokens tokens,
    bool muted,
    String rangeText,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Text(
            widget.task.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.0,
              color: muted ? tokens.textMuted : tokens.textPrimary,
              decoration: muted
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
            ),
          ),
        ),
        SizedBox(width: tokens.space1),
        Text(
          rangeText,
          maxLines: 1,
          style: AppTheme.tabular(
            textTheme.labelSmall!.copyWith(
              fontSize: 10,
              height: 1.0,
              color: tokens.textSecondary,
            ),
          ),
        ),
        if (widget.onOpenTree != null) ...<Widget>[
          SizedBox(width: tokens.space1),
          GestureDetector(
            key: ValueKey<String>('timeline_tree_${widget.task.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onOpenTree,
            child: Icon(
              Icons.account_tree_outlined,
              size: 11,
              color: _hovered ? tokens.accentPrimary : tokens.textMuted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMultiLineBody(
    TextTheme textTheme,
    AppTokens tokens,
    bool muted,
    String rangeText,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                widget.task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: muted ? tokens.textMuted : tokens.textPrimary,
                  decoration: muted
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
              ),
            ),
            if (widget.onOpenTree != null) ...<Widget>[
              SizedBox(width: tokens.space1),
              GestureDetector(
                key: ValueKey<String>('timeline_tree_${widget.task.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onOpenTree,
                child: Tooltip(
                  message: '查看关联树',
                  child: Icon(
                    Icons.account_tree_outlined,
                    size: 12,
                    color: _hovered ? tokens.accentPrimary : tokens.textMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
        Text(
          rangeText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(
            textTheme.labelSmall!.copyWith(
              fontSize: 11,
              color: tokens.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
