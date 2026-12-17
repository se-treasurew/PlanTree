import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_drop_service.dart';
import '../../../domain/services/planning_parent_service.dart';

class WorkspaceLinkPreview extends StatelessWidget {
  const WorkspaceLinkPreview({
    super.key,
    required this.data,
    required this.source,
    required this.target,
    required this.start,
    required this.end,
    required this.bounds,
  });

  final PlanningSnapshot data;
  final TaskItem source;
  final TreeDisplayNode? target;
  final Offset start;
  final Offset end;
  final Rect? bounds;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final node = target;
    final drop = node == null
        ? null
        : const PlanningDropService().parentDrop(data, source, node);
    final parent = drop?.parent;
    final cross =
        parent != null &&
        const PlanningParentService().isCrossPeriod(
          data,
          parent,
          source.granularity,
          source.periodKey,
        );
    final hint =
        drop?.reason ??
        (node == null
            ? '拖到上级卡片或独立任务分组，松开空白处取消'
            : '${cross ? '跨期关联' : '更换上级'} · ${node.title}');
    final color = drop?.reason != null ? t.semanticOverdue : t.accentPrimary;
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            key: const ValueKey('link-preview'),
            painter: _Wire(start, end, color, t.borderWidth),
          ),
        ),
        if (bounds case final rect?)
          Positioned.fromRect(
            rect: rect,
            child: DecoratedBox(
              key: const ValueKey('link-target'),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .08),
                border: Border.all(color: color, width: 2 * t.borderWidth),
                borderRadius: BorderRadius.circular(t.radiusMd),
              ),
            ),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: EdgeInsets.all(t.space2),
            padding: EdgeInsets.symmetric(
              horizontal: t.space3,
              vertical: t.space2,
            ),
            decoration: BoxDecoration(
              color: t.bgSurface,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: color, width: t.borderWidth),
            ),
            child: Text(
              hint,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall!
                  .copyWith(color: color),
            ),
          ),
        ),
      ],
    );
  }
}

class _Wire extends CustomPainter {
  const _Wire(this.start, this.end, this.color, this.width);
  final Offset start;
  final Offset end;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..strokeWidth = width * 2
      ..style = PaintingStyle.stroke;
    final mid = (start.dx + end.dx) / 2;
    canvas.drawPath(
      Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(mid, start.dy, mid, end.dy, end.dx, end.dy),
      ink,
    );
    canvas.drawCircle(end, 4, ink..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_Wire oldDelegate) =>
      start != oldDelegate.start ||
      end != oldDelegate.end ||
      color != oldDelegate.color ||
      width != oldDelegate.width;
}
