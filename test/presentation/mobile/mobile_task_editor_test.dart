import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/presentation/widgets/task_editor_dialog.dart';
import 'package:plantree/presentation/widgets/task_schedule_reminder_field.dart';

const ValueKey<String> _openEditor = ValueKey<String>('open_test_editor');
const ValueKey<String> _saveTask = ValueKey<String>('editor_save_button');
const ValueKey<String> _title = ValueKey<String>('editor_title_input');
const ValueKey<String> _start = ValueKey<String>('editor_开始_minute');
const ValueKey<String> _end = ValueKey<String>('editor_结束_minute');
const ValueKey<String> _startInput = ValueKey<String>('editor_开始_input');
const ValueKey<String> _endInput = ValueKey<String>('editor_结束_input');

Future<void> _openEditorRoute(
  WidgetTester tester, {
  required Size viewport,
  int? keyboardHeight,
  bool fullScreen = true,
  String? taskColorUnavailableReason,
  Future<bool> Function(BuildContext, TaskEditorResult)? onSave,
  required ValueChanged<TaskEditorResult?> onComplete,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight(),
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            key: _openEditor,
            onPressed: () async => onComplete(
              await showTaskEditorDialog(
                context,
                anchorDate: DateTime(2026, 12, 2),
                today: DateTime(2026, 12, 2),
                allLiveTasks: const <TaskItem>[],
                initialStartMinute: 1411,
                initialEndMinute: 1435,
                fullScreen: fullScreen,
                taskColorUnavailableReason: taskColorUnavailableReason,
                onSave: onSave,
              ),
            ),
            child: const Text('打开'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(_openEditor));
  await tester.pumpAndSettle();
  if (keyboardHeight != null) {
    tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight.toDouble());
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'header and save stay visible while changing fields and rotating',
    (tester) async {
      TaskEditorResult? result;
      await _openEditorRoute(
        tester,
        viewport: const Size(320, 660),
        onComplete: (value) => result = value,
      );
      final header = find.byKey(const ValueKey('mobile_editor_heading'));
      final save = find.byKey(_saveTask);
      final title = find.byKey(_title);
      final start = find.byKey(_startInput);
      final y = tester.getTopLeft(header).dy;
      await tester.enterText(title, '横竖屏保留标题');
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header).dy, y);
      expect(save.hitTestable(), findsOneWidget);
      await tester.enterText(start, '2105');
      tester.view.physicalSize = const Size(660, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(find.text('2105'), findsOneWidget);
      expect(find.text('横竖屏保留标题'), findsOneWidget);
      expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(120));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(result?.title, '横竖屏保留标题');
      expect(result?.startMinute, 1265);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('existing non-preset lead time remains selected on mobile', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: SizedBox(
            width: 230,
            child: TaskScheduleReminderField(
              offset: 17,
              onChanged: (_) {},
              touchTarget: true,
            ),
          ),
        ),
      ),
    );
    final picker = find.byKey(const ValueKey('editor_reminder_picker'));
    expect(tester.widget<DropdownButton<int?>>(picker).value, 17);
    expect(find.text('提前 17 分钟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('chooses a named color on a narrow phone', (
    WidgetTester tester,
  ) async {
    TaskEditorResult? result;
    await _openEditorRoute(
      tester,
      viewport: const Size(360, 720),
      onComplete: (TaskEditorResult? value) => result = value,
    );
    await tester.enterText(find.byKey(_title), '颜色测试');
    final Finder picker = find.byKey(
      const ValueKey<String>('editor_color_picker'),
    );
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('黄色').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_saveTask));
    await tester.pumpAndSettle();
    expect(result?.color, TaskColor.yellow);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows upgrade guidance and disables unavailable color options', (
    WidgetTester tester,
  ) async {
    const String reason = '升级同步服务后可编辑任务色标。';
    await _openEditorRoute(
      tester,
      viewport: const Size(360, 720),
      taskColorUnavailableReason: reason,
      onComplete: (_) {},
    );
    final Finder picker = find.byKey(
      const ValueKey<String>('editor_color_picker'),
    );
    await tester.ensureVisible(picker);
    expect(tester.widget<DropdownButton<String>>(picker).onChanged, isNull);
    expect(find.text(reason), findsOneWidget);
  });

  testWidgets('submits typed off-grid minutes with the field still focused', (
    WidgetTester tester,
  ) async {
    TaskEditorResult? result;
    await _openEditorRoute(
      tester,
      viewport: const Size(800, 760),
      fullScreen: false,
      onComplete: (TaskEditorResult? value) => result = value,
    );
    await tester.enterText(find.byKey(_title), '键盘录入');
    await tester.enterText(find.byKey(_startInput), '9:15');
    await tester.enterText(find.byKey(_endInput), '917');
    await tester.tap(find.byKey(_saveTask));
    await tester.pumpAndSettle();

    expect(result?.startMinute, 555);
    expect(result?.endMinute, 557);
    expect(tester.takeException(), isNull);
  });

  testWidgets('validates draft and keeps it after save is declined', (
    WidgetTester tester,
  ) async {
    TaskEditorResult? result;
    int attempts = 0;
    await _openEditorRoute(
      tester,
      viewport: const Size(360, 720),
      keyboardHeight: 300,
      onSave: (_, _) async => ++attempts > 1,
      onComplete: (TaskEditorResult? value) => result = value,
    );
    final Finder save = find.byKey(_saveTask);
    final Finder start = find.byKey(_startInput);
    final Finder end = find.byKey(_endInput);
    await tester.enterText(find.byKey(_title), '保留任务草稿');
    await tester.ensureVisible(start);
    await tester.enterText(start, '2400');
    await tester.ensureVisible(end);
    await tester.enterText(end, '0000');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('请输入 00:00–23:59'), findsOneWidget);
    expect(find.text('请输入 00:01–24:00'), findsOneWidget);
    expect(attempts, 0);

    await tester.ensureVisible(start);
    await tester.enterText(start, '2359');
    await tester.ensureVisible(end);
    await tester.enterText(end, '2400');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('2359'), findsOneWidget);
    expect(find.text('2400'), findsOneWidget);
    expect(attempts, 1);
    expect(result, isNull);

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(result?.title, '保留任务草稿');
    expect(result?.startMinute, 1439);
    expect(result?.endMinute, 1440);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'fixes validation and save above the keyboard on a narrow phone',
    (WidgetTester tester) async {
      TaskEditorResult? result;
      await _openEditorRoute(
        tester,
        viewport: const Size(360, 720),
        keyboardHeight: 300,
        onComplete: (TaskEditorResult? value) => result = value,
      );

      final Finder save = find.byKey(_saveTask);
      expect(tester.getSize(save).height, greaterThanOrEqualTo(48));
      expect(tester.getBottomRight(save).dy, lessThanOrEqualTo(420));
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('请输入任务标题'), findsOneWidget);
      await tester.enterText(find.byKey(_title), '  手机日程  ');
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(result?.title, '手机日程');
      expect(result?.startMinute, 1411);
      expect(result?.endMinute, 1435);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keeps actions visible with a landscape keyboard and handles back',
    (WidgetTester tester) async {
      bool closed = false;
      await _openEditorRoute(
        tester,
        viewport: const Size(700, 360),
        keyboardHeight: 240,
        onComplete: (TaskEditorResult? value) {
          expect(value, isNull);
          closed = true;
        },
      );
      expect(
        tester.getBottomRight(find.byKey(_saveTask)).dy,
        lessThanOrEqualTo(120),
      );
      expect(tester.takeException(), isNull);

      expect(find.byTooltip('返回'), findsOneWidget);
      await tester.enterText(find.byKey(_title), '保留的标题');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(closed, isFalse);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(12, 35));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('保留的标题'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(find.byKey(_saveTask), findsNothing);
    },
  );

  testWidgets(
    'preserves off-grid values and allows a final quarter ending at 24:00',
    (WidgetTester tester) async {
      await _openEditorRoute(
        tester,
        viewport: const Size(360, 720),
        onComplete: (_) {},
      );
      final Finder start = find.byKey(_start);
      final Finder end = find.byKey(_end);
      await tester.ensureVisible(start);
      expect(tester.widget<DropdownButton<int>>(start).value, 1411);
      expect(tester.widget<DropdownButton<int>>(end).value, 1435);
      await tester.tap(start);
      await tester.pumpAndSettle();
      final Finder options = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      final Finder finalStart = find.descendant(
        of: options,
        matching: find.text('23:45'),
      );
      await tester.scrollUntilVisible(finalStart, 48, scrollable: options);
      await tester.pumpAndSettle();
      await tester.tap(finalStart);
      await tester.pumpAndSettle();

      expect(tester.widget<DropdownButton<int>>(start).value, 1425);
      expect(tester.widget<DropdownButton<int>>(end).value, 1440);
      expect(tester.takeException(), isNull);
    },
  );
}
