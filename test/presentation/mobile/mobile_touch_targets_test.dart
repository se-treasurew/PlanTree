import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/presentation/views/settings/account_sync_button.dart';
import 'package:plantree/presentation/views/settings/account_sync_dialog_frame.dart';
import 'package:plantree/presentation/widgets/mini_calendar_popover.dart';
import 'package:plantree/presentation/widgets/overdue_task_row.dart';
import 'package:plantree/presentation/widgets/parent_picker_option_row.dart';
import 'package:plantree/presentation/widgets/period_picker_dialog.dart';

const TaskItem _overdueTask = TaskItem(
  id: 'overdue',
  title: '窄屏逾期任务',
  granularity: Granularity.day,
  periodKey: '2026-12-01',
  originalPeriodKey: '2026-12-01',
  createdAtUtcMs: 1000,
  updatedAtUtcMs: 1000,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required TargetPlatform platform,
  Size size = const Size(360, 720),
  double textScale = 1.5,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight().copyWith(platform: platform),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );
}

Widget _overdueRow() => OverdueTaskRow(
  task: _overdueTask,
  onCompleteCatchUp: () {},
  onDeferToToday: () {},
  onDeferPickDate: () {},
  onCancelTask: () {},
);

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  testWidgets('Android mini calendar keeps 48px cells at narrow large text', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showMiniCalendarDialog(
            context,
            initialDate: DateTime(2026, 12, 2),
            today: DateTime(2026, 12, 2),
            title: '选择日期',
          ),
          child: const Text('打开'),
        ),
      ),
      platform: TargetPlatform.android,
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(tester.getSize(key('mini_cal_day_2026-12-02')), const Size(48, 48));
    expect(tester.getSize(key('mini_cal_prev_month')).height, 48);
    expect(tester.getSize(key('mini_cal_next_month')).height, 48);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android period actions and overdue controls remain touchable', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showTargetPeriodPickerDialog(
            context,
            granularity: Granularity.month,
            initialPeriodKey: '2026-12',
            today: DateTime(2026, 12, 2),
            title: '选择月份',
          ),
          child: const Text('打开'),
        ),
      ),
      platform: TargetPlatform.android,
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(tester.getSize(key('period_picker_previous')).height, 48);
    expect(tester.getSize(key('period_picker_next')).height, 48);
    expect(tester.getSize(key('period_picker_confirm')).height, 48);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Android parent and overdue rows use large targets without overflow',
    (WidgetTester tester) async {
      await _pump(
        tester,
        SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: <Widget>[
              ParentPickerOptionRow(
                selected: false,
                plainLabel: '无父任务',
                onTap: () {},
              ),
              _overdueRow(),
            ],
          ),
        ),
        platform: TargetPlatform.android,
      );

      expect(
        tester.getSize(find.byType(ParentPickerOptionRow)).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.getSize(key('overdue_title_overdue')).height, 48);
      for (final String action in <String>[
        'done',
        'defer_today',
        'defer_pick',
        'cancel',
      ]) {
        expect(tester.getSize(key('overdue_${action}_overdue')).height, 48);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Windows calendar, parent, and overdue controls stay compact', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      Column(
        children: <Widget>[
          SizedBox(
            width: 288,
            child: MiniCalendarGrid(
              selectedDate: DateTime(2026, 12, 2),
              today: DateTime(2026, 12, 2),
              onSelectDate: (_) {},
            ),
          ),
          ParentPickerOptionRow(
            selected: false,
            plainLabel: '无父任务',
            onTap: () {},
          ),
          _overdueRow(),
        ],
      ),
      platform: TargetPlatform.windows,
      size: const Size(800, 600),
      textScale: 1,
    );

    expect(tester.getSize(key('mini_cal_day_2026-12-02')).height, 28);
    expect(tester.getSize(key('mini_cal_prev_month')).height, lessThan(48));
    expect(
      tester.getSize(find.byType(ParentPickerOptionRow)).height,
      lessThan(48),
    );
    expect(tester.getSize(key('overdue_title_overdue')).height, lessThan(48));
    expect(tester.getSize(key('overdue_done_overdue')).height, lessThan(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android account dialog actions stay touchable and wrap', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      AccountSyncDialogFrame(
        title: '连接同步服务器',
        onClose: () {},
        actions: <Widget>[
          AccountSyncButton(label: '取消', onTap: () {}),
          AccountSyncButton(
            key: const ValueKey<String>('account_test_submit'),
            label: '确认连接',
            isPrimary: true,
            onTap: () {},
          ),
        ],
        children: const <Widget>[Text('账号同步内容在窄屏与大字体下保持可读。')],
      ),
      platform: TargetPlatform.android,
    );

    expect(tester.getSize(key('account_sync_dialog_close')).height, 48);
    expect(tester.getSize(key('account_test_submit')).height, 48);
    expect(tester.takeException(), isNull);
  });
}
