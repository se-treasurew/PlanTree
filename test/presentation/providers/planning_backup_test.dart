import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/local/planning_scope.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/workspace_providers.dart';

class _MemoryFile implements BackupFileService {
  String? saved;
  @override
  Future<String?> pickOpenJsonPath() async => saved == null ? null : 'input';
  @override
  Future<String> readUtf8File(String path) async => saved!;
  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) async =>
      'output';
  @override
  Future<void> writeUtf8File(String path, String content) async {
    saved = content;
  }
}

void main() {
  for (final classic in [false, true]) {
    test(
      'settings round-trips ${classic ? "legacy" : "planning"} data through the active workspace',
      () async {
        final file = _MemoryFile();
        Future<(ProviderContainer, Future<void> Function())> open({
          bool legacy = false,
        }) async {
          final db = AppDatabase(NativeDatabase.memory());
          if (!legacy) await markLocalPlanning(db);
          final scope = ProviderContainer(
            overrides: [
              backupFileServiceProvider.overrideWithValue(file),
              planningRepositoryProvider.overrideWithValue(
                legacy ? null : LocalPlanningRepository(db),
              ),
              taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
            ],
          );
          var closed = false;
          Future<void> close() async {
            if (closed) return;
            closed = true;
            scope.dispose();
            await db.close();
          }

          addTearDown(close);
          return (scope, close);
        }

        final (source, closeSource) = await open(legacy: classic);
        final goal = await source
            .read(planningRepositoryProvider)
            ?.saveGoal(title: '长期研究');
        final taskRepo = source.read(taskRepositoryProvider);
        final task = await taskRepo.createTask(
          CreateTaskInput(
            title: '验证备份',
            granularity: Granularity.day,
            periodKey: '2026-12-31',
            goalId: goal?.id,
          ),
        );
        await taskRepo.deferTask(
          taskId: task.id,
          targetPeriodKey: '2027-01-01',
        );
        final export = await source
            .read(settingsActionsProvider)
            .exportJsonBackup();
        expect(export.taskCount, 1);
        final payload = jsonDecode(file.saved!) as Map<String, dynamic>;
        expect(payload['format_version'], classic ? 1 : 2);
        await closeSource();
        final (destination, _) = await open();
        final settings = destination.read(settingsActionsProvider);
        expect((await settings.restoreJsonBackup()).taskCount, 1);
        final planning = destination.read(planningRepositoryProvider)!;
        final restored = await planning.loadCurrent();
        expect(restored.tasks[task.id]?.periodKey, '2027-01-01');
        expect(restored.tasks[task.id]?.deferCount, 1);
        expect(restored.tasks[task.id]?.goalId, goal?.id);
        final records = (await planning.loadHistory(task.id)).history;
        if (classic) {
          expect(restored.goals, isEmpty);
          expect(records, isEmpty);
        } else {
          expect(restored.goals.values.single.title, '长期研究');
          expect(records.single.path, ['长期研究']);
          expect(records.single.origin, '2026-12-31');
          expect(await planning.exportBackup(), payload);
        }
        await expectLater(
          settings.restoreJsonBackup(),
          throwsA(isA<RestoreNotAllowedException>()),
        );
        expect((await planning.loadCurrent()).tasks.keys.single, task.id);
      },
    );
  }
}
