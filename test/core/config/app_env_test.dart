import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

void main() {
  test('defaults to real local data for both debug and release builds', () {
    final AppEnvironment release = AppEnvironment.resolve(
      isReleaseBuild: true,
      nativeProfile: 'prod',
    );
    final AppEnvironment debug = AppEnvironment.resolve(isReleaseBuild: false);

    expect(release.isSandbox, isFalse);
    expect(release.databaseName, 'plantree');
    expect(release.allowInsecureLocal, isTrue);
    expect(release.sandboxPreferenceFile('day_pane_layout.json'), isNull);
    expect(debug.isSandbox, isFalse);
    expect(debug.databaseName, 'plantree');
    expect(debug.allowInsecureLocal, isTrue);
  });

  test('explicitly configured builds select the sandbox', () {
    final AppEnvironment preview = AppEnvironment.resolve(
      isReleaseBuild: true,
      configuredEnvironment: 'dev',
    );
    final AppEnvironment debugSandbox = AppEnvironment.resolve(
      isReleaseBuild: false,
      configuredEnvironment: 'dev',
    );

    expect(preview.isSandbox, isTrue);
    expect(preview.databaseName, 'plantree_dev');
    expect(debugSandbox.databaseName, preview.databaseName);
  });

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
        configuredEnvironment: 'dev',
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
