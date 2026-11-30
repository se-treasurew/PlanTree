import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/granularity.dart';
import 'linear_surface_button.dart';
import 'mini_calendar_popover.dart';

/// Target period picker reused for explicit forward deferral, task copy, and
/// editor period changes.
Future<String?> showTargetPeriodPickerDialog(
  BuildContext context, {
  required Granularity granularity,
  required String initialPeriodKey,
  required DateTime today,
  required String title,
  String? strictlyAfterPeriodKey,
}) async {
  if (granularity == Granularity.day) {
    final DateTime? initialDate =
        PeriodKeyUtils.tryParseDayKey(initialPeriodKey);
    DateTime? minDateInclusive;
    if (strictlyAfterPeriodKey != null) {
      final String nextAllowed =
          PeriodKeyUtils.shiftDayKey(strictlyAfterPeriodKey, 1);
      minDateInclusive = PeriodKeyUtils.tryParseDayKey(nextAllowed);
    }

    final DateTime seedDate = (minDateInclusive != null &&
            (initialDate == null || initialDate.isBefore(minDateInclusive)))
        ? minDateInclusive
        : (initialDate ?? today);

    final DateTime? picked = await showMiniCalendarDialog(
      context,
      initialDate: seedDate,
      today: today,
      minDateInclusive: minDateInclusive,
      title: title,
    );
    return picked == null ? null : PeriodKeyUtils.formatDayKey(picked);
  }

  return showDialog<String>(
    context: context,
    builder: (BuildContext _) {
      return _CoarsePeriodPickerDialog(
        granularity: granularity,
        initialPeriodKey: initialPeriodKey,
        title: title,
        strictlyAfterPeriodKey: strictlyAfterPeriodKey,
      );
    },
  );
}

class _CoarsePeriodPickerDialog extends StatefulWidget {
  const _CoarsePeriodPickerDialog({
    required this.granularity,
    required this.initialPeriodKey,
    required this.title,
    this.strictlyAfterPeriodKey,
  });

  final Granularity granularity;
  final String initialPeriodKey;
  final String title;
  final String? strictlyAfterPeriodKey;

  @override
  State<_CoarsePeriodPickerDialog> createState() =>
      _CoarsePeriodPickerDialogState();
}

class _CoarsePeriodPickerDialogState extends State<_CoarsePeriodPickerDialog> {
  late String _currentKey;

  @override
  void initState() {
    super.initState();
    if (widget.strictlyAfterPeriodKey != null &&
        widget.granularity.comparePeriodKeys(
              widget.initialPeriodKey,
              widget.strictlyAfterPeriodKey!,
            ) <=
            0) {
      _currentKey =
          widget.granularity.shiftPeriodKey(widget.strictlyAfterPeriodKey!, 1);
    } else {
      _currentKey = widget.initialPeriodKey;
    }
  }

  bool get _canStepBackward {
    if (widget.strictlyAfterPeriodKey == null) {
      return true;
    }
    final String prev = widget.granularity.shiftPeriodKey(_currentKey, -1);
    return widget.granularity.comparePeriodKeys(
          prev,
          widget.strictlyAfterPeriodKey!,
        ) >
        0;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Dialog(
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: SizedBox(
        width: 320,
        child: Padding(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(widget.title, style: textTheme.titleLarge),
              SizedBox(height: tokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  LinearSurfaceButton(
                    icon: Icons.chevron_left,
                    compact: true,
                    onTap: _canStepBackward
                        ? () => setState(() {
                              _currentKey = widget.granularity
                                  .shiftPeriodKey(_currentKey, -1);
                            })
                        : null,
                  ),
                  Text(
                    '${widget.granularity.label} · $_currentKey',
                    style: AppTheme.tabular(textTheme.bodyLarge!),
                  ),
                  LinearSurfaceButton(
                    icon: Icons.chevron_right,
                    compact: true,
                    onTap: () => setState(() {
                      _currentKey =
                          widget.granularity.shiftPeriodKey(_currentKey, 1);
                    }),
                  ),
                ],
              ),
              SizedBox(height: tokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  LinearSurfaceButton(
                    label: '取消',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  SizedBox(width: tokens.space2),
                  LinearSurfaceButton(
                    label: '确定',
                    isPrimary: true,
                    onTap: () => Navigator.of(context).pop(_currentKey),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
