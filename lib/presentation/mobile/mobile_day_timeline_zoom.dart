part of 'mobile_day_timeline.dart';

enum _TimelineZoom {
  compact(1.5, '1.5×', '紧凑'),
  standard(2.5, '2.5×', '标准'),
  detail(4.0, '4×', '详细');

  const _TimelineZoom(this.ppm, this.label, this.description);
  final double ppm;
  final String label;
  final String description;
}

class _ZoomToolbar extends StatelessWidget {
  const _ZoomToolbar({
    required this.zoom,
    required this.onZoom,
    required this.onPick,
    required this.onCreate,
  });

  final _TimelineZoom zoom;
  final ValueChanged<_TimelineZoom> onZoom;
  final VoidCallback? onPick;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final target = tokens.touchTargetMin;
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: '新建排期任务',
            child: TextButton(
              onPressed: onCreate,
              style: TextButton.styleFrom(
                minimumSize: Size.square(target),
                padding: EdgeInsets.symmetric(horizontal: tokens.space2),
                alignment: AlignmentDirectional.centerStart,
              ),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final short =
                      bounds.maxWidth <
                      MediaQuery.textScalerOf(context).scale(12) * 7;
                  return Text(
                    short ? '新建排期' : '点空白处新建',
                    style: type.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                },
              ),
            ),
          ),
        ),
        for (final level in _TimelineZoom.values)
          Semantics(
            selected: level == zoom,
            label: '${level.description}时间轴',
            child: TextButton(
              key: ValueKey('mobile_timeline_zoom_${level.name}'),
              onPressed: () => onZoom(level),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: tokens.space1),
                minimumSize: Size.square(target),
                fixedSize: Size.square(target),
                visualDensity: VisualDensity.standard,
                backgroundColor: level == zoom
                    ? tokens.bgSelected
                    : tokens.bgHover,
                foregroundColor: level == zoom
                    ? tokens.accentPrimary
                    : tokens.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  level.label,
                  style: AppTheme.tabular(type.labelMedium!).copyWith(
                    color: level == zoom
                        ? tokens.accentPrimary
                        : tokens.textSecondary,
                    fontWeight: level == zoom
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          tooltip: '浏览已排期任务',
          onPressed: onPick,
          icon: const Icon(Icons.list_alt_outlined),
        ),
      ],
    );
  }
}
