import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import 'preview_controller.dart';

/// In a column the scale is already visible above the task. Use the
/// available second line for the date at this location. The inspector
/// shows both dates and the full event description.
String timeLaneCaption(TreeDisplayNode node, WorkspaceTreeController c) {
  final key = node.period!;
  String date(String period) {
    if (node.scale == Granularity.week) {
      final range = Granularity.week.tryParsePeriodRange(period)!;
      String md(DateTime d) => '${d.month}/${d.day}';
      if (c.onlyMonth &&
          (range.start.year == c.month.year ||
              range.end.year == c.month.year)) {
        return '${md(range.start)}–${md(range.end)}';
      }
    }
    if (node.scale == Granularity.day &&
        c.onlyMonth &&
        period.startsWith(c.monthKey)) {
      return period.substring(5).replaceAll('-', '/');
    }
    return period;
  }

  if (node.record case final old?) {
    return [date(old.origin), '原计划', if (old.wasOverdue) '曾逾期'].join(' · ');
  }
  final task = node.task!;
  return [
    date(key),
    if (const TaskLifecycleService().isOverdue(task, c.data.today))
      '逾期'
    else if (!task.isTodo)
      task.status.label,
    if (node.archivedBy != null) '已归档',
    if (task.parent.isIndependent && node.children.isEmpty) '独立',
  ].join(' · ');
}

/// Zoom scales these world-space text sizes down to about 10–12 logical
/// pixels. Stack the date and state so that four columns can fit on a phone.
class TimeLaneOverview extends StatelessWidget {
  const TimeLaneOverview({
    super.key,
    required this.title,
    required this.caption,
    required this.color,
    required this.accent,
    required this.selected,
    required this.picking,
    required this.deferred,
  });

  final String title;
  final String caption;
  final Color? color;
  final Color accent;
  final bool selected;
  final bool picking;
  final bool deferred;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = AppTheme.tabular(
      Theme.of(context).textTheme.bodySmall!
          .copyWith(fontSize: 23, height: 1.2, color: accent),
    );
    final text = deferred ? '$caption · 顺延' : caption;
    return Semantics(
      label: '$title，$text',
      excludeSemantics: true,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (color != null)
            Positioned(
              left: t.space1,
              top: t.space2,
              bottom: t.space2,
              width: t.space1,
              child: ColoredBox(color: color!),
            ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.space2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (picking)
                      Icon(
                        selected
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        color: t.accentPrimary,
                      ),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(
                          fontSize: 26,
                          fontWeight: FontWeight.w500,
                          color: selected ? t.accentPrimary : t.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: t.space2),
                Text(
                  text,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TimeLaneOutline extends CustomPainter {
  const TimeLaneOutline(this.tokens, this.historical, this.inPath);
  final AppTokens tokens;
  final bool historical;
  final bool inPath;

  @override
  void paint(Canvas canvas, Size size) {
    final t = tokens;
    final rect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(t.borderWidth / 2),
      Radius.circular(t.radiusMd),
    );
    final edge = (Path()..addRRect(rect)).computeMetrics().first;
    final stroke = Path();
    final step = historical ? t.space2 : t.space3;
    for (double d = 0; d < edge.length; d += step) {
      stroke.addPath(edge.extractPath(d, d + step * .6), Offset.zero);
    }
    canvas.drawPath(
      stroke,
      Paint()
        ..color = inPath
            ? t.accentPrimary.withValues(alpha: .55)
            : historical
            ? t.textMuted
            : t.borderStrong
        ..style = PaintingStyle.stroke
        ..strokeWidth = t.borderWidth,
    );
  }

  @override
  bool shouldRepaint(TimeLaneOutline old) =>
      old.tokens != tokens ||
      old.historical != historical ||
      old.inPath != inPath;
}
