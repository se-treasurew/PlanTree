import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';

class TaskEditorPeriodField extends StatelessWidget {
  const TaskEditorPeriodField({
    super.key,
    required this.granularity,
    required this.periodKey,
    required this.touchTarget,
    required this.onPick,
  });

  final Granularity granularity;
  final String periodKey;
  final bool touchTarget;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: context.tokens.space3,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: <Widget>[
      Text('周期', style: Theme.of(context).textTheme.bodySmall),
      LinearSurfaceButton(
        key: const ValueKey<String>('editor_period_picker'),
        icon: Icons.calendar_today_outlined,
        label: PeriodFormatters.formatPeriodBadge(granularity, periodKey),
        compact: true,
        touchTarget: touchTarget,
        onTap: onPick,
      ),
    ],
  );
}
