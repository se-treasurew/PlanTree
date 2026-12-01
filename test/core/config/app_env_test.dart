import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

void main() {
  test('retains V1 paths for normal release builds', () {
    final AppEnvironment environment = AppEnvironment.resolve(
      isReleaseBuild: true,
      nativeProfile: 'prod',
    );

    expect(environment.isSandbox, isFalse);
    expect(environment.databaseName, 'plantree');
    expect(environment.sandboxPreferenceFile('day_pane_layout.json'), isNull);
  });

  test(
    'debug, profile and explicitly configured builds select the sandbox',
    () {
      final AppEnvironment debug = AppEnvironment.resolve(
        isReleaseBuild: false,
      );
      final AppEnvironment preview = AppEnvironment.resolve(
        isReleaseBuild: true,
        configuredEnvironment: 'dev',
      );

      expect(debug.isSandbox, isTrue);
      expect(debug.databaseName, 'plantree_dev');
      expect(preview.databaseName, debug.databaseName);
    },
  );

  test('named instances select independent database and preferences paths', () {
    final AppEnvironment first = AppEnvironment.resolve(
      isReleaseBuild: true,
      nativeProfile: 'dev-alpha',
    );
    final AppEnvironment second = AppEnvironment.resolve(
      isReleaseBuild: true,
      nativeProfile: 'dev-beta',
    );
    final Directory appData = Directory('app-data');
    final String separator = Platform.pathSeparator;

    expect(first.databaseName, 'plantree_dev_alpha');
    expect(second.databaseName, 'plantree_dev_beta');
    for (final String name in <String>[
      'day_pane_layout.json',
      'desktop_note_window.json',
      'update_prefs.json',
    ]) {
      expect(
        first.sandboxPreferenceFile(name, baseDirectory: appData)?.path,
        'app-data${separator}PlanTree-Dev-alpha$separator$name',
      );
      expect(
        second.sandboxPreferenceFile(name, baseDirectory: appData)?.path,
        'app-data${separator}PlanTree-Dev-beta$separator$name',
      );
    }
  });

  test('accepts the full length of a Windows instance label', () {
    const String label = '0123456789abcdefghijklmnopqrstuv';
    final AppEnvironment environment = AppEnvironment.resolve(
      isReleaseBuild: true,
      nativeProfile: 'dev-$label',
    );

    expect(environment.databaseName, 'plantree_dev_$label');
  });

  test('rejects an unsafe profile or a production runner for sandbox Dart', () {
    for (final String profile in <String>[
      '../prod',
      'dev\\other',
      'dev-alpha/../prod',
      'ALPHA',
      '',
    ]) {
      expect(
        () => AppEnvironment.resolve(
          isReleaseBuild: true,
          nativeProfile: profile,
        ),
        throwsFormatException,
      );
    }
    expect(
      () => AppEnvironment.resolve(
        isReleaseBuild: true,
        configuredEnvironment: 'dev',
        nativeProfile: 'prod',
      ),
      throwsStateError,
    );
  });

  test(
    'opening the sandbox leaves the production SQLite file untouched',
    () async {
      final Directory temporary = await Directory.systemTemp.createTemp(
        'plantree_environment_test_',
      );
      addTearDown(() => temporary.delete(recursive: true));
      final DriftNativeOptions options = DriftNativeOptions(
        databaseDirectory: () async => temporary,
        tempDirectoryPath: () async => temporary.path,
      );
      final String separator = Platform.pathSeparator;
      final File production = File(
        '${temporary.path}${separator}plantree.sqlite',
      );
      await production.writeAsString(
        'stand-in for the existing production database',
      );

      final AppEnvironment environment = AppEnvironment.resolve(
        isReleaseBuild: false,
      );
      final AppDatabase sandbox = AppDatabase.defaults(
        name: environment.databaseName,
        native: options,
      );
      addTearDown(sandbox.close);
      final LocalTaskRepository repository = LocalTaskRepository(sandbox);

      await repository.createTask(
        const CreateTaskInput(
          title: 'sandbox task',
          granularity: Granularity.day,
          periodKey: '2026-12-02',
        ),
      );

      expect(
        await File('${temporary.path}${separator}plantree_dev.sqlite').exists(),
        isTrue,
      );
      expect(
        await production.readAsString(),
        'stand-in for the existing production database',
      );
    },
  );
}
