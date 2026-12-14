import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import 'linear_surface_button.dart';
import 'mini_calendar_cell.dart';
import 'period_formatters.dart';

/// Opens a restrained Linear-style mini calendar dialog to pick a local date.
Future<DateTime?> showMiniCalendarDialog(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime today,
  DateTime? minDateInclusive,
  String? title,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppTokens tokens = dialogContext.tokens;
      final bool touchTarget =
          Theme.of(dialogContext).platform == TargetPlatform.android;
      return Dialog(
        backgroundColor: tokens.bgSurface,
        elevation: 0,
        insetPadding: touchTarget
            ? EdgeInsets.all(tokens.space1)
            : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: SizedBox(
          width: touchTarget ? 344 : 288,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(
              touchTarget ? tokens.space1 : tokens.space4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (title != null) ...<Widget>[
                  Text(
                    title,
                    style: Theme.of(dialogContext).textTheme.titleSmall,
                  ),
                  SizedBox(height: tokens.space3),
                ],
                MiniCalendarGrid(
                  selectedDate: initialDate,
                  today: today,
                  minDateInclusive: minDateInclusive,
                  onSelectDate: (DateTime picked) {
                    Navigator.of(dialogContext).pop(picked);
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Embeddable ISO Monday-start 6x7 mini calendar grid.
class MiniCalendarGrid extends StatefulWidget {
  const MiniCalendarGrid({
    super.key,
    required this.selectedDate,
    required this.today,
    required this.onSelectDate,
    this.minDateInclusive,
  });

  final DateTime selectedDate;
  final DateTime today;
  final ValueChanged<DateTime> onSelectDate;
  final DateTime? minDateInclusive;

  @override
  State<MiniCalendarGrid> createState() => _MiniCalendarGridState();
}

class _MiniCalendarGridState extends State<MiniCalendarGrid> {
  late int _displayYear;
  late int _displayMonth;

  @override
  void initState() {
    super.initState();
    _displayYear = widget.selectedDate.year;
    _displayMonth = widget.selectedDate.month;
  }

  void _shiftMonth(int delta) {
    final int total = (_displayYear * 12) + (_displayMonth - 1) + delta;
    setState(() {
      _displayYear = total ~/ 12;
      _displayMonth = (total % 12) + 1;
    });
  }

  List<DateTime> _buildGridDates() {
    final DateTime firstUtc = DateTime.utc(_displayYear, _displayMonth, 1);
    final int leading = firstUtc.weekday - DateTime.monday;
    final DateTime gridStartUtc = firstUtc.subtract(Duration(days: leading));
    return List<DateTime>.generate(42, (int index) {
      final DateTime d = gridStartUtc.add(Duration(days: index));
      return DateTime(d.year, d.month, d.day);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touchTarget =
        Theme.of(context).platform == TargetPlatform.android;
    final DateTime selected = PeriodKeyUtils.dateOnly(widget.selectedDate);
    final DateTime today = PeriodKeyUtils.dateOnly(widget.today);
    final DateTime? minDate = widget.minDateInclusive == null
        ? null
        : PeriodKeyUtils.dateOnly(widget.minDateInclusive!);
    final List<DateTime> dates = _buildGridDates();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              PeriodFormatters.formatYearMonth(_displayYear, _displayMonth),
              style: AppTheme.tabular(textTheme.bodyLarge!),
            ),
            const Spacer(),
            LinearSurfaceButton(
              key: const ValueKey<String>('mini_cal_prev_month'),
              icon: Icons.chevron_left,
              compact: true,
              touchTarget: touchTarget,
              tooltip: '上个月',
              onTap: () => _shiftMonth(-1),
            ),
            SizedBox(width: tokens.space1),
            LinearSurfaceButton(
              key: const ValueKey<String>('mini_cal_next_month'),
              icon: Icons.chevron_right,
              compact: true,
              touchTarget: touchTarget,
              tooltip: '下个月',
              onTap: () => _shiftMonth(1),
            ),
          ],
        ),
        SizedBox(height: tokens.space3),
        Row(
          children: PeriodFormatters.weekdayShortLabels
              .map(
                (String dayLabel) => Expanded(
                  child: Center(
                    child: Text(
                      dayLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        SizedBox(height: tokens.space2),
        for (int row = 0; row < 6; row++)
          Row(
            children: List<Widget>.generate(7, (int col) {
              final DateTime cellDate = dates[(row * 7) + col];
              final bool isDisabled =
                  minDate != null && cellDate.isBefore(minDate);

              return Expanded(
                child: MiniCalendarCell(
                  date: cellDate,
                  inMonth: cellDate.month == _displayMonth,
                  isSelected: cellDate == selected,
                  isToday: cellDate == today,
                  isDisabled: isDisabled,
                  onTap: isDisabled
                      ? null
                      : () => widget.onSelectDate(cellDate),
                ),
              );
            }),
          ),
      ],
    );
  }
}
