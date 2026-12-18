part of 'preview_node.dart';

/// All levels keep the same card rectangle and the same gesture handlers.
class _CardContent extends StatelessWidget {
  const _CardContent({
    required this.node,
    required this.tallLane,
    required this.selected,
    required this.picking,
    required this.hidden,
    required this.label,
    required this.caption,
    required this.level,
    required this.layers,
    required this.marker,
  });

  final TreeDisplayNode node;
  final bool tallLane;
  final bool selected;
  final bool picking;
  final bool hidden;
  final PreviewLabel label;
  final String caption;
  final CanvasDetail level;
  final WorkspaceLayers? layers;
  final Widget? marker;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final overview = level == CanvasDetail.overview;
    final close = level == CanvasDetail.close;
    final style = Theme.of(context).textTheme.bodySmall!;
    final note = close && layers?.shows(CanvasLayer.notes) == true
        ? (node.task?.note ?? node.goal?.note)?.trim()
        : null;
    final color = layers?.shows(CanvasLayer.colors) == true
        ? node.task?.color ?? node.goal?.color
        : null;
    final count = layers == null ? 0 : node.task?.deferCount ?? 0;
    if (overview && tallLane) {
      return TimeLaneOverview(
        key: ValueKey('overview-${node.nodeId}'),
        title: node.title,
        caption: caption,
        color: color == null ? null : t.taskColor(color),
        accent: hidden ? t.textSecondary : label.color,
        selected: selected,
        picking: picking,
        deferred: count > 0,
      );
    }
    final heading = node.kind == DisplayKind.goal || selected;
    final muted = hidden || node.record != null;
    final icon = picking
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : label.icon;
    final title = Text(
      node.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.tabular(
        style.copyWith(
          fontSize: overview
              ? 22
              : count > 0
              ? 13
              : 14,
          height: close ? 1.15 : null,
          letterSpacing: count > 0 ? 0 : null,
          color: selected
              ? t.accentPrimary
              : muted
              ? t.textSecondary
              : t.textPrimary,
          fontWeight: heading ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    );

    final subtitle = Text(
      caption,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.tabular(
        style.copyWith(
          fontSize: 11,
          height: close ? 1.15 : null,
          color: hidden ? t.textSecondary : label.color,
        ),
      ),
    );
    final scale = MediaQuery.textScalerOf(context);
    return Semantics(
      label: overview ? '${node.title}，$caption' : null,
      excludeSemantics: overview,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (color != null)
            Positioned(
              left: t.space1,
              top: t.space2,
              bottom: t.space2,
              width: t.space1,
              child: DecoratedBox(
                key: ValueKey('color-${node.nodeId}'),
                decoration: BoxDecoration(
                  color: t.taskColor(color),
                  borderRadius: BorderRadius.circular(t.radiusSm),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(
              left: t.space3,
              right: overview || (!close && node.children.isEmpty)
                  ? t.space2
                  : 0,
            ),
            child: Row(
              key: ValueKey('${level.name}-${node.nodeId}'),
              children: [
                Icon(
                  icon,
                  size: overview ? 32 : 17,
                  color: hidden ? t.textMuted : label.color,
                ),
                SizedBox(width: close ? t.space1 : t.space2),
                if (overview)
                  Expanded(child: title)
                else
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: title),
                            if (count > 0)
                              Padding(
                                padding: EdgeInsets.only(left: t.space1),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: scale.scale(48),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '顺延$count次',
                                      style: AppTheme.tabular(
                                        style.copyWith(
                                          fontSize: 11,
                                          letterSpacing: 0,
                                          color: t.accentPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ?marker,
                          ],
                        ),
                        SizedBox(height: close ? t.borderWidth : t.space1),
                        if (close)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: scale.scale(160),
                              ),
                              child: subtitle,
                            ),
                          )
                        else
                          subtitle,
                        if (note != null && note.isNotEmpty)
                          Text(
                            note,
                            key: ValueKey('note-${node.nodeId}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.copyWith(
                              fontSize: 11,
                              height: 1.15,
                              color: t.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeMarker extends StatelessWidget {
  const _TimeMarker({required this.readOnly});
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final hint = readOnly
        ? '历史安排只读，打开详情可定位当前安排'
        : mobile
        ? '长按拖动到顶部改期栏或其他周期'
        : '按住左键拖到顶部改期栏或其他周期';
    final marker = readOnly
        ? Text(
            '只读',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontSize: 11, color: t.textSecondary),
          )
        : MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Icon(Icons.drag_indicator, size: 16, color: t.textSecondary),
          );
    return Padding(
      padding: EdgeInsets.only(left: t.space1),
      // Mobile long-press belongs to the task, never to a tooltip.
      child: mobile
          ? Semantics(hint: hint, child: marker)
          : Tooltip(message: hint, child: marker),
    );
  }
}
