import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_action_target.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

typedef _Result = ({String id, String title, String detail, String terms});

Iterable<_Result> _entries(PlanningSnapshot data) sync* {
  for (final goal in data.goals.values) {
    final detail = goal.isArchived ? '已归档 · 长期目标' : '长期目标';
    yield (
      id: 'goal:${goal.id}',
      title: goal.title,
      detail: detail,
      terms: '${goal.title} ${goal.note ?? ''} $detail'.toLowerCase(),
    );
  }
  for (final item in data.tasks.values) {
    final path = data.pathFor(item);
    final detail = [
      if (data.archiveSource(item) != null) '已归档',
      item.periodKey,
      item.status.label,
      if (path.isEmpty) '独立任务' else ...path,
    ].join(' · ');
    yield (
      id: 'task:${item.id}',
      title: item.title,
      detail: detail,
      terms: '${item.title} ${item.note ?? ''} $detail'.toLowerCase(),
    );
  }
}

Future<void> searchWorkspace(
  BuildContext context,
  WorkspaceTreeController c,
) async {
  final t = context.tokens;
  final style = Theme.of(context).textTheme;
  final mobile = Theme.of(context).platform == TargetPlatform.android;
  final entries = _entries(c.data).toList();
  var results = entries;
  final id = await showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) => PlanningDialog(
        scroll: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 500),
          child: Padding(
            padding: EdgeInsets.all(t.space3),
            child: LayoutBuilder(
              builder: (context, bounds) {
                // In landscape the keyboard can leave less than two rows.
                // Keep the field mounted while the keyboard animates.
                final split = bounds.maxHeight < 144 && bounds.maxWidth >= 320;
                final input = Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('workspace-search'),
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: split ? '搜索' : '搜索标题、备注、周期或路径',
                          prefixIcon: const Icon(Icons.search, size: 18),
                        ),
                        onTapOutside: (_) => FocusScope.of(context).unfocus(),
                        onSubmitted: (_) {
                          if (mobile && results.length != 1) {
                            FocusScope.of(context).unfocus();
                          } else if (results.isNotEmpty) {
                            Navigator.pop(dialog, results.first.id);
                          }
                        },
                        onChanged: (value) => update(() {
                          final terms = value.toLowerCase().trim().split(
                            RegExp(r'\s+'),
                          );
                          results = entries
                              .where((r) => terms.every(r.terms.contains))
                              .toList();
                        }),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialog),
                      tooltip: '关闭搜索',
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                );
                final matches = ListView.builder(
                  key: ObjectKey(results),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: results.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      if (split && results.isNotEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        results.isEmpty
                            ? c.tasksOnly
                                  ? '没有匹配的任务'
                                  : '没有匹配的任务或长期目标'
                            : '全部周期 · ${results.length} 项 · 定位时展开路径并清除筛选',
                        style: AppTheme.tabular(style.bodySmall!),
                      );
                    }
                    final item = results[i - 1];
                    return LinearActionTarget(
                      key: ValueKey('result-${item.id}'),
                      onTap: () => Navigator.pop(dialog, item.id),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: split ? t.space2 : t.space3,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: split ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              item.detail,
                              maxLines: split ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.tabular(
                                style.bodySmall!.copyWith(
                                  color: t.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
                return Flex(
                  direction: split ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: t.space2,
                  children: [
                    SizedBox(
                      width: split ? bounds.maxWidth * .46 : null,
                      child: input,
                    ),
                    Expanded(child: matches),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  if (id == null || !context.mounted) return;
  if (!c.data.tasks.containsKey(id.substring(5)) &&
      !c.data.goals.containsKey(id.substring(5))) {
    planningMessage(context, '该任务或目标已删除，请重新搜索。');
    return;
  }
  c.editor.reveal(id);
  if (c.graph) c.editor.focus.requestFocus();
}
