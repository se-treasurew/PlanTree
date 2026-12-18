import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/screen_orientation_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(key(label));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tap(tester, 'mobile_tree_orientation');
    final Finder sheet = find.descendant(
      of: key('mobile_tree_orientation_options'),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(key(label), 80, scrollable: sheet);
    await tap(tester, label);
  }

  testWidgets(
    'keeps screen direction requests separate and applies only in the tree tab',
    (WidgetTester tester) async {
      final List<List<Object?>> requests = <List<Object?>>[];
      final TestDefaultBinaryMessenger messenger =
          tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          requests.add(List<Object?>.of(call.arguments as List<Object?>));
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final AppDatabase database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await database.close();
      });
      final LocalTaskRepository tasks = LocalTaskRepository(database);
      await tasks.createTask(
        const CreateTaskInput(
          title: '年度任务',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            planningRepositoryProvider.overrideWithValue(
              LocalPlanningRepository(database),
            ),
            taskRepositoryProvider.overrideWithValue(tasks),
            settingsRepositoryProvider.overrideWithValue(
              LocalSettingsRepository(database),
            ),
            localClockProvider.overrideWithValue(() => DateTime(2026, 12, 3)),
          ],
          child: MaterialApp(
            theme: AppTheme.crispLight(),
            home: const MobileWorkspace(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'mobile_nav_tree');
      expect(key('workspace-tab-goal'), findsOneWidget);
      await tap(tester, 'workspace-tab-time');
      expect(requests, isEmpty);

      await choose(tester, 'mobile_tree_screen_orientation_landscape');
      expect(requests, <List<String>>[
        <String>[
          'DeviceOrientation.landscapeLeft',
          'DeviceOrientation.landscapeRight',
        ],
      ]);
      tester.view.physicalSize = const Size(640, 360);
      await tester.pumpAndSettle();
      expect(key('workspace-tab-time'), findsOneWidget);
      expect(key('workspace-tab-classic'), findsNothing);
      await tester.tap(find.byTooltip('切换到列表'));
      await tester.pumpAndSettle();
      await tap(tester, 'mobile_tree_orientation');
      expect(key('mobile_tree_orientation_vertical'), findsNothing);
      await tap(tester, 'mobile_tree_screen_orientation_portrait');
      expect(requests.last, <String>['DeviceOrientation.portraitUp']);
      tester.view.physicalSize = const Size(390, 780);
      await tester.pumpAndSettle();
      await tap(tester, 'mobile_nav_calendar');
      expect(requests.last, isEmpty);
      await tap(tester, 'mobile_nav_tree');
      expect(requests.last, <String>['DeviceOrientation.portraitUp']);
      await choose(tester, 'mobile_tree_screen_orientation_system');
      expect(requests.last, isEmpty);
      await choose(tester, 'mobile_tree_screen_orientation_landscape');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(requests, hasLength(7));
      expect(requests.last, isEmpty);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'serializes screen requests and drops changes superseded during a pending call',
    (WidgetTester tester) async {
      final List<List<Object?>> requests = <List<Object?>>[];
      final Completer<void> first = Completer<void>();
      final TestDefaultBinaryMessenger messenger =
          tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          requests.add(List<Object?>.of(call.arguments as List<Object?>));
          if (requests.length == 1) await first.future;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final ScreenOrientationService service =
          ScreenOrientationService.instance;
      final Object previous = Object();
      final Object active = Object();
      service.request(previous, ScreenOrientationPreference.landscape);
      await tester.pump();
      expect(requests, hasLength(1));

      service.request(previous, ScreenOrientationPreference.portrait);
      service.release(previous);
      service.request(active, ScreenOrientationPreference.portrait);
      service.release(previous);
      await tester.pump();
      expect(requests, hasLength(1));
      first.complete();
      await tester.pump();
      expect(requests, hasLength(2));
      expect(requests.last, <String>['DeviceOrientation.portraitUp']);

      service.release(active);
      await tester.pump();
      expect(requests, hasLength(3));
      expect(requests.last, isEmpty);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
    }),
  );
}
