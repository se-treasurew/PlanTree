import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

const String _day = '2026-12-07';
const String _nextDay = '2026-12-08';

CreateTaskInput _task(String title, int start, int end, {String day = _day}) =>
    CreateTaskInput(
      title: title,
      granularity: Granularity.day,
      periodKey: day,
      startMinute: start,
      endMinute: end,
    );

Future<ScheduleOverlapException> _overlap(Future<TaskItem> write) async {
  try {
    await write;
  } on ScheduleOverlapException catch (error) {
    return error;
  }
  throw StateError('Expected an overlap requiring confirmation');
}

void main() {
  late LocalTaskRepository repository;

  setUp(() {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    repository = LocalTaskRepository(database);
    addTearDown(database.close);
  });

  test(
    'checks live occupancy on the target day and allows adjacent times',
    () async {
      final TaskItem done = await repository.createTask(_task('已完成', 540, 600));
      final TaskItem cancelled = await repository.createTask(
        _task('已取消', 570, 650),
      );
      final TaskItem deleted = await repository.createTask(
        _task('已删除', 570, 650),
      );
      await repository.createTask(_task('其他日期', 570, 650, day: _nextDay));
      await repository.setTaskStatus(taskId: done.id, status: TaskStatus.done);
      await repository.setTaskStatus(
        taskId: cancelled.id,
        status: TaskStatus.cancelled,
      );
      await repository.softDeleteTask(deleted.id);

      final ScheduleOverlapException overlap = await _overlap(
        repository.createTask(
          _task('重叠', 570, 600),
          checkScheduleOverlap: true,
        ),
      );
      expect(overlap.periodKey, _day);
      expect(overlap.startMinute, 570);
      expect(overlap.endMinute, 600);
      expect(overlap.conflicts.map((task) => task.id), [done.id]);
      expect(await repository.getByPeriod(Granularity.day, _day), hasLength(2));

      final TaskItem adjacent = await repository.createTask(
        _task('相接', 600, 650),
        checkScheduleOverlap: true,
      );
      expect(adjacent.startMinute, 600);
    },
  );

  test(
    'approval checks for new or moved overlaps before storing the task',
    () async {
      final TaskItem existing = await repository.createTask(
        _task('已有', 540, 600),
      );
      final CreateTaskInput proposed = _task('新增', 570, 630);
      final ScheduleOverlapException first = await _overlap(
        repository.createTask(proposed, checkScheduleOverlap: true),
      );
      final TaskItem other = await repository.createTask(
        _task('另一项', 610, 640),
      );
      final ScheduleOverlapException second = await _overlap(
        repository.createTask(
          proposed,
          checkScheduleOverlap: true,
          overlapApproval: first.approval,
        ),
      );
      expect(second.conflicts.map((task) => task.id), [existing.id, other.id]);

      await repository.updateTask(
        UpdateTaskInput(taskId: existing.id, endMinute: 605),
      );
      final ScheduleOverlapException third = await _overlap(
        repository.createTask(
          proposed,
          checkScheduleOverlap: true,
          overlapApproval: second.approval,
        ),
      );
      expect(third.conflicts.first.endMinute, 605);
      expect(await repository.getAllLive(), hasLength(2));

      await repository.softDeleteTask(other.id);
      await repository.createTask(
        proposed,
        checkScheduleOverlap: true,
        overlapApproval: third.approval,
      );
      expect(await repository.getAllLive(), hasLength(2));
    },
  );

  test(
    'checks only occupancy changes and excludes the task being edited',
    () async {
      final TaskItem task = await repository.createTask(_task('编辑', 540, 600));
      final TaskItem existing = await repository.createTask(
        _task('另一个', 575, 640),
      );
      final TaskItem renamed = await repository.updateTask(
        UpdateTaskInput(taskId: task.id, title: '新标题', remindOffsetMinutes: 10),
        checkScheduleOverlap: true,
      );
      final UpdateTaskInput edit = UpdateTaskInput(
        taskId: task.id,
        endMinute: 605,
        expectedSchedule: renamed,
      );
      final ScheduleOverlapException overlap = await _overlap(
        repository.updateTask(edit, checkScheduleOverlap: true),
      );
      expect(overlap.conflicts.map((task) => task.id), [existing.id]);
      expect(await repository.getById(task.id), renamed);

      final TaskItem saved = await repository.updateTask(
        edit,
        checkScheduleOverlap: true,
        overlapApproval: overlap.approval,
      );
      expect(saved.endMinute, 605);
      expect(saved.remindOffsetMinutes, 10);
    },
  );

  test(
    'copy and defer each check the destination, including a same-day copy',
    () async {
      final TaskItem source = await repository.createTask(
        _task('源任务', 540, 600),
      );
      final TaskItem existing = await repository.createTask(
        _task('目标日已有', 540, 600, day: _nextDay),
      );
      final ScheduleOverlapException sameDay = await _overlap(
        repository.copyTaskToPeriod(
          sourceTaskId: source.id,
          targetPeriodKey: _day,
          checkScheduleOverlap: true,
        ),
      );
      expect(sameDay.conflicts.map((task) => task.id), [source.id]);

      final ScheduleOverlapException copy = await _overlap(
        repository.copyTaskToPeriod(
          sourceTaskId: source.id,
          targetPeriodKey: _nextDay,
          checkScheduleOverlap: true,
        ),
      );
      expect(copy.conflicts.map((task) => task.id), [existing.id]);
      final ScheduleOverlapException defer = await _overlap(
        repository.deferTask(
          taskId: source.id,
          targetPeriodKey: _nextDay,
          checkScheduleOverlap: true,
        ),
      );
      expect(defer.conflicts.map((task) => task.id), [existing.id]);
      expect(await repository.getById(source.id), source);
      final TaskItem deferred = await repository.deferTask(
        taskId: source.id,
        targetPeriodKey: _nextDay,
        checkScheduleOverlap: true,
        overlapApproval: defer.approval,
      );
      expect(deferred.periodKey, _nextDay);
      expect(deferred.deferCount, 1);
    },
  );

  test('rejects approval after the proposed schedule changed', () async {
    final TaskItem source = await repository.createTask(_task('源任务', 540, 600));
    await repository.createTask(_task('目标日已有', 540, 600, day: _nextDay));
    final ScheduleOverlapException overlap = await _overlap(
      repository.copyTaskToPeriod(
        sourceTaskId: source.id,
        targetPeriodKey: _nextDay,
        checkScheduleOverlap: true,
      ),
    );
    await repository.updateTask(
      UpdateTaskInput(taskId: source.id, startMinute: 600, endMinute: 630),
    );
    await expectLater(
      repository.copyTaskToPeriod(
        sourceTaskId: source.id,
        targetPeriodKey: _nextDay,
        checkScheduleOverlap: true,
        overlapApproval: overlap.approval,
      ),
      throwsA(isA<DomainValidationException>()),
    );
    expect(await repository.getAllLive(), hasLength(2));
  });

  test('reactivating a canceled task requires confirmation', () async {
    final TaskItem task = await repository.createTask(_task('恢复任务', 540, 600));
    final TaskItem occupied = await repository.createTask(
      _task('已有排期', 540, 600),
    );
    await repository.setTaskStatus(
      taskId: task.id,
      status: TaskStatus.cancelled,
      checkScheduleOverlap: true,
    );
    final ScheduleOverlapException overlap = await _overlap(
      repository.setTaskStatus(
        taskId: task.id,
        status: TaskStatus.todo,
        checkScheduleOverlap: true,
      ),
    );
    expect(overlap.conflicts.map((task) => task.id), [occupied.id]);
    expect((await repository.getById(task.id))?.status, TaskStatus.cancelled);
    final TaskItem restored = await repository.setTaskStatus(
      taskId: task.id,
      status: TaskStatus.todo,
      checkScheduleOverlap: true,
      overlapApproval: overlap.approval,
    );
    expect(restored.status, TaskStatus.todo);
  });
}
