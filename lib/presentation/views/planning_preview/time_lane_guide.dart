import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';

/// Fixed to the viewport vertically, projected through the live camera
/// horizontally. Only four headings move when the user pans a large scene.
class TimeLaneGuide extends StatelessWidget {
  const TimeLaneGuide({
    super.key,
    required this.camera,
    required this.extent,
    required this.height,
    required this.counts,
    required this.guides,
  });

  final TransformationController camera;
  final double extent;
  final double height;
  final Map<Granularity, int> counts;
  final bool guides;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final scales = Granularity.values.reversed.toList();
    return IgnorePointer(
      child: ValueListenableBuilder<Matrix4>(
        valueListenable: camera,
        builder: (_, transform, _) {
          final start = transform.getTranslation().x;
          final step = extent * transform.getMaxScaleOnAxis() / scales.length;
          final full = step >= 70;
          // At extreme zoom-out the whole drawing can be narrower than a
          // single title. Keep the four labels legible in the header strip.
          final tiny = step < 24;
          Widget title(Granularity scale) {
            final count = counts[scale] ?? 0;
            final label = '${scale.label}任务';
            return FittedBox(
              key: ValueKey('time-heading-${scale.name}'),
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    full || tiny ? label : scale.label,
                    semanticsLabel: label,
                    style: style.titleSmall?.copyWith(color: t.textPrimary),
                  ),
                  if (count > 0 && step >= 94) ...[
                    SizedBox(width: t.space2),
                    Text(
                      '$count',
                      style: AppTheme.tabular(
                        style.bodySmall!.copyWith(color: t.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }

          return Stack(
            children: [
              if (guides && !tiny)
                for (var i = 1; i < scales.length; i++)
                  Positioned(
                    top: height,
                    bottom: 0,
                    left: start + step * i,
                    width: t.borderWidth,
                    child: ColoredBox(color: t.borderSubtle),
                  ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.bgCanvas,
                    border: Border(
                      bottom: BorderSide(
                        width: t.borderWidth,
                        color: t.borderSubtle,
                      ),
                    ),
                  ),
                  child: tiny
                      ? Row(
                          children: [
                            for (final scale in scales)
                              Expanded(child: title(scale)),
                          ],
                        )
                      : LayoutBuilder(
                          builder: (_, box) => Stack(
                            children: [
                              for (final (i, scale) in scales.indexed)
                                if (start + step * (i + 1) > 0 &&
                                    start + step * i < box.maxWidth)
                                  Positioned(
                                    left: math.max(0, start + step * i),
                                    right: math.max(
                                      0,
                                      box.maxWidth - start - step * (i + 1),
                                    ),
                                    top: 0,
                                    bottom: 0,
                                    child: title(scale),
                                  ),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
