import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/android_reminder_scheduler.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/presentation/mobile/android_reminder_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('test/plantree/reminder_ui');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Finder key(String value) => find.byKey(ValueKey<String>(value));

  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: AndroidReminderSettings(
              permissions: AndroidReminderPermissions(channel: channel),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('toggles notifications and exact alarms off and back on', (
    WidgetTester tester,
  ) async {
    bool notificationsEnabled = true;
    bool exactAlarmsEnabled = true;
    int requestCalls = 0;
    int exactSettingsCalls = 0;

    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      switch (call.method) {
        case 'setPreferences':
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          if (args['notifications_enabled'] is bool) {
            notificationsEnabled = args['notifications_enabled']! as bool;
          }
          if (args['exact_alarms_enabled'] is bool) {
            exactAlarmsEnabled = args['exact_alarms_enabled']! as bool;
          }
        case 'requestPermission':
          requestCalls++;
        case 'exactAlarmSettings':
          exactSettingsCalls++;
          return null;
      }
      return <String, bool>{
        'notifications_allowed': true,
        'exact_alarms_allowed': true,
        'notifications_enabled': notificationsEnabled,
        'exact_alarms_enabled': exactAlarmsEnabled,
      };
    });

    await pumpSettings(tester);
    expect(key('android_reminder_notifications_toggle'), findsOneWidget);
    expect(key('android_reminder_exact_toggle'), findsOneWidget);

    await tester.tap(key('android_reminder_exact_toggle'));
    await tester.pumpAndSettle();
    expect(exactAlarmsEnabled, isFalse);
    expect(find.textContaining('已关闭精确闹钟'), findsOneWidget);

    await tester.tap(key('android_reminder_exact_toggle'));
    await tester.pumpAndSettle();
    expect(exactAlarmsEnabled, isTrue);
    expect(exactSettingsCalls, 0);

    await tester.tap(key('android_reminder_notifications_toggle'));
    await tester.pumpAndSettle();
    expect(notificationsEnabled, isFalse);
    expect(key('android_reminder_exact_toggle'), findsNothing);
    expect(find.textContaining('已关闭，本机暂不发送锁屏任务提醒'), findsOneWidget);

    await tester.tap(key('android_reminder_notifications_toggle'));
    await tester.pumpAndSettle();
    expect(notificationsEnabled, isTrue);
    expect(key('android_reminder_exact_toggle'), findsOneWidget);
    expect(requestCalls, 0);
  });

  testWidgets('guides to OS authorization when permissions are denied', (
    WidgetTester tester,
  ) async {
    bool notificationsAllowed = false;
    bool notificationsEnabled = true;
    bool exactAlarmsEnabled = false;
    int requestCalls = 0;
    int exactSettingsCalls = 0;

    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      switch (call.method) {
        case 'setPreferences':
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          if (args['notifications_enabled'] is bool) {
            notificationsEnabled = args['notifications_enabled']! as bool;
          }
          if (args['exact_alarms_enabled'] is bool) {
            exactAlarmsEnabled = args['exact_alarms_enabled']! as bool;
          }
        case 'requestPermission':
          requestCalls++;
          notificationsAllowed = true;
        case 'exactAlarmSettings':
          exactSettingsCalls++;
          return null;
      }
      return <String, bool>{
        'notifications_allowed': notificationsAllowed,
        'exact_alarms_allowed': false,
        'notifications_enabled': notificationsEnabled,
        'exact_alarms_enabled': exactAlarmsEnabled,
      };
    });

    await pumpSettings(tester);
    expect(key('android_reminder_exact_toggle'), findsNothing);

    await tester.tap(key('android_reminder_notifications_toggle'));
    await tester.pumpAndSettle();
    expect(requestCalls, 1);
    expect(key('android_reminder_exact_toggle'), findsOneWidget);

    await tester.tap(key('android_reminder_exact_toggle'));
    await tester.pumpAndSettle();
    expect(exactAlarmsEnabled, isTrue);
    expect(exactSettingsCalls, 1);
  });
}
