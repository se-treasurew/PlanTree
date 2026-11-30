import 'package:flutter/widgets.dart';

import '../../core/theme/app_tokens.dart';

/// Minimal geometric PlanTree brand emblem rendered crisply at any DPI.
class PlanTreeBrandMark extends StatelessWidget {
  const PlanTreeBrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.accentPrimary,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: CustomPaint(
        painter: _PlanTreeGlyphPainter(color: tokens.bgSurface),
      ),
    );
  }
}

class _PlanTreeGlyphPainter extends CustomPainter {
  const _PlanTreeGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = color
      ..strokeWidth = (size.width * 0.095).clamp(1.6, 3.0)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final Paint fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final double cx = size.width * 0.50;
    final double topY = size.height * 0.27;
    final double midY = size.height * 0.56;
    final double botY = size.height * 0.77;
    final double leftX = size.width * 0.30;
    final double rightX = size.width * 0.70;
    final double branchY = size.height * 0.44;
    final double nodeR = (size.width * 0.10).clamp(1.8, 3.6);

    canvas.drawLine(Offset(cx, topY), Offset(cx, botY), stroke);
    canvas.drawLine(Offset(cx, midY), Offset(leftX, branchY), stroke);
    canvas.drawLine(Offset(cx, midY), Offset(rightX, branchY), stroke);

    canvas.drawCircle(Offset(cx, topY), nodeR, fill);
    canvas.drawCircle(Offset(leftX, branchY), nodeR, fill);
    canvas.drawCircle(Offset(rightX, branchY), nodeR, fill);
  }

  @override
  bool shouldRepaint(covariant _PlanTreeGlyphPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
