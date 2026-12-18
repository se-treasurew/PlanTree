import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/task_context_menu.dart';
import 'planning_actions.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';
import 'workspace_create_menu.dart';
import 'workspace_edit_workflow.dart';
import 'workspace_search.dart';

enum _Command {
  rename('修改标题', '双击'),
  child('添加下级', 'Tab'),
  sibling('添加同级', 'Enter'),
  link('更换上级', 'L'),
  defer('顺延', 'D'),
  select('多选', 'V'),
  lock('锁定位置', ''),
  unlock('解锁位置', ''),
  details('节点详情', '');

  const _Command(this.title, this.hint);
  final String title;
  final String hint;
}

bool _canAdd(TreeDisplayNode node) =>
    node.goal?.canAddTasks == true ||
    (node.task != null &&
        node.archivedBy == null &&
        node.scale != Granularity.day);

void _run(
  BuildContext context,
  WorkspaceTreeController c,
  TreeDisplayNode node,
  _Command command,
) {
  final task = node.task;
  switch (command) {
    case _Command.rename:
      c.editor.rename(node);
    case _Command.child:
      if (_canAdd(node)) {
        unawaited(createWorkspaceTask(context, c, parent: node));
      } else {
        planningMessage(context, '请选择未归档的长期目标、年、月或周任务，再添加下级。');
      }
    case _Command.sibling:
      if (node.goal != null) {
        unawaited(openPlanningEditor(context, c, goal: true));
      } else if (task != null && node.archivedBy == null) {
        unawaited(createWorkspaceTask(context, c, sibling: task));
      }
    case _Command.link:
      if (task != null) {
        unawaited(
          runWorkspaceEdit(context, c, EditKind.reparent, only: task.id),
        );
      }
    case _Command.defer:
      if (task?.isTodo == true) {
        unawaited(
          performPlanningAction(context, c, node, PlanningAction.defer),
        );
      }
    case _Command.select:
      c.editor.toggle(initial: node);
    case _Command.lock:
    case _Command.unlock:
      unawaited(c.layout.setLocked({node.nodeId}, command == _Command.lock));
    case _Command.details:
      break;
  }
}

Future<void> nodeMenu(
  BuildContext context,
  WorkspaceTreeController c,
  TreeDisplayNode node,
  Offset position,
  VoidCallback details,
) async {
  if (c.editor.multi || c.saving) return;
  final editable = node.task != null || node.goal != null;
  if (!editable && !c.layout.active) {
    details();
    return;
  }
  c.select(node);
  if (c.calendarTasks case final workflow?) {
    final task = node.task;
    if (task == null) return details();
    await showTaskContextMenu(
      context: context,
      globalPosition: position,
      task: task,
      callbacks: workflow.buildMenuCallbacks(
        task,
        isSubtreeCollapsed: c.folded.contains(node.nodeId),
        onToggleSubtree: node.children.isEmpty
            ? null
            : () => c.toggleFold(node),
      ),
    );
    return;
  }
  final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final t = context.tokens;
  final menu = await showMenu<_Command>(
    context: context,
    position: RelativeRect.fromRect(
      box.globalToLocal(position) & Size.zero,
      Offset.zero & box.size,
    ),
    color: t.bgSurface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(t.radiusLg),
      side: BorderSide(color: t.borderStrong, width: t.borderWidth),
    ),
    items: [
      for (final action in [
        if (c.layout.active)
          c.layout.locked(node.nodeId) ? _Command.unlock : _Command.lock,
        if (editable) _Command.rename,
        if (_canAdd(node)) _Command.child,
        if (editable && node.archivedBy == null) _Command.sibling,
        if (node.task != null) _Command.link,
        if (node.task?.isTodo == true) _Command.defer,
        if (c.editor.accepts(node)) _Command.select,
        _Command.details,
      ])
        PopupMenuItem<_Command>(
          value: action,
          height: 36,
          child: Row(
            children: [
              Expanded(child: Text(action.title)),
              Text(
                action.hint,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: t.textSecondary),
              ),
            ],
          ),
        ),
    ],
  );
  if (menu == null || !context.mounted) return;
  final active = c.projection[node.nodeId];
  if (active == null) return;
  if (menu == _Command.details) {
    details();
  } else {
    _run(context, c, active, menu);
  }
}

KeyEventResult canvasKey(
  BuildContext context,
  WorkspaceTreeController c,
  KeyEvent event, {
  required void Function(bool all) frame,
  required VoidCallback cancelDrag,
}) {
  const skip = KeyEventResult.ignored;
  const used = KeyEventResult.handled;
  final editor = c.editor;
  if (!editor.focus.hasPrimaryFocus ||
      editor.editing != null ||
      !c.graph ||
      !(ModalRoute.isCurrentOf(context) ?? true)) {
    return skip;
  }
  final key = event.logicalKey;
  final keyboard = HardwareKeyboard.instance;
  if (key == LogicalKeyboardKey.space && event is KeyUpEvent) {
    editor.setPan(false);
    return used;
  }
  if (c.saving ||
      event is! KeyDownEvent ||
      keyboard.isAltPressed ||
      keyboard.isMetaPressed) {
    return skip;
  }
  if (keyboard.isControlPressed) {
    if (keyboard.isShiftPressed) return skip;
    if (key == LogicalKeyboardKey.keyF) {
      unawaited(searchWorkspace(context, c));
    } else if (key == LogicalKeyboardKey.keyZ ||
        key == LogicalKeyboardKey.keyY) {
      if (editor.canReverse &&
          editor.willRedo == (key == LogicalKeyboardKey.keyY)) {
        unawaited(reverseWorkspace(context, c));
      }
    } else {
      return skip;
    }
    return used;
  }
  if (keyboard.isShiftPressed) return skip;
  final node = c.selected;
  switch (key) {
    case LogicalKeyboardKey.keyV:
      if (c.tasksOnly) return skip;
      cancelDrag();
      editor.toggle();
    case LogicalKeyboardKey.escape:
      cancelDrag();
      if (editor.multi) {
        editor.toggle();
      } else {
        editor.clearSelection();
      }
    case LogicalKeyboardKey.space:
      cancelDrag();
      editor.setPan(true);
    case LogicalKeyboardKey.keyN:
      unawaited(createWorkspaceTask(context, c));
    case LogicalKeyboardKey.home:
      frame(true);
    case LogicalKeyboardKey.keyF:
      frame(false);
    case LogicalKeyboardKey.keyL:
    case LogicalKeyboardKey.keyD:
      final move = key == LogicalKeyboardKey.keyL;
      final workflow = c.calendarTasks;
      if (workflow != null) {
        final task = node?.task;
        if (task == null || (!move && !task.isTodo)) return skip;
        unawaited(
          move ? workflow.openEditDialog(task) : workflow.handleDeferPick(task),
        );
      } else if (editor.multi) {
        unawaited(
          runWorkspaceEdit(
            context,
            c,
            move ? EditKind.reparent : EditKind.defer,
          ),
        );
      } else if (node?.task != null) {
        _run(context, c, node!, move ? _Command.link : _Command.defer);
      }
    case LogicalKeyboardKey.enter:
    case LogicalKeyboardKey.numpadEnter:
    case LogicalKeyboardKey.tab:
      if (node == null ||
          editor.multi ||
          (node.task == null && node.goal == null)) {
        return skip;
      }
      _run(
        context,
        c,
        node,
        key == LogicalKeyboardKey.tab ? _Command.child : _Command.sibling,
      );
    default:
      return skip;
  }
  return used;
}
