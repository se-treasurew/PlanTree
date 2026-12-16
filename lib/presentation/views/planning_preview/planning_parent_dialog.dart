import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../widgets/linear_action_target.dart';
import 'planning_dialog.dart';

const _service = PlanningParentService();

Future<bool> confirmParentPeriod(
  BuildContext context,
  PlanningSnapshot data,
  TaskParent parent,
  Granularity scale,
  String period,
) async {
  if (!_service.isCrossPeriod(data, parent, scale, period)) return true;
  final target = data.tasks[parent.taskId]!;
  return confirmPlanningAction(
    context,
    title: '确认跨期关联',
    message:
        '当前任务在 $period，上级「${target.title}」在 ${target.periodKey}。关联后两个周期保持不变。',
    confirm: '仍然关联',
  );
}

Future<TaskParent?> choosePlanningParent(
  BuildContext context,
  PlanningSnapshot data, {
  required Granularity scale,
  required String period,
  required TaskParent? current,
  String? childId,
  Set<TaskParent> excluded = const {},
}) {
  var query = '';
  final t = context.tokens;
  final style = Theme.of(context).textTheme;
  return showDialog<TaskParent>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) {
        final choices = _service
            .choices(
              data,
              scale: scale,
              period: period,
              childId: childId,
              query: query,
            )
            .where((option) => !excluded.contains(option.parent))
            .toList();
        return PlanningDialog(
          scroll: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 500),
            child: ListView.builder(
              padding: EdgeInsets.all(t.space3),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: choices.isEmpty ? 2 : choices.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('选择上级', style: style.titleMedium),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(dialog),
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: '取消选择',
                          ),
                        ],
                      ),
                      TextField(
                        key: const ValueKey('planning-parent-search'),
                        decoration: const InputDecoration(
                          hintText: '搜索长期目标或上级任务',
                          prefixIcon: Icon(Icons.search, size: 18),
                        ),
                        onTapOutside: (_) => FocusScope.of(context).unfocus(),
                        onChanged: (input) => update(() => query = input),
                      ),
                      SizedBox(height: t.space2),
                      Text('只列出未归档的长期目标和更大周期的任务。', style: style.bodySmall),
                      SizedBox(height: t.space2),
                    ],
                  );
                }
                if (choices.isEmpty) return const Text('没有匹配的上级');
                final item = choices[index - 1];
                final selected = item.parent == current;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: LinearActionTarget(
                    checked: selected,
                    onTap: () => Navigator.pop(dialog, item.parent),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: selected ? t.bgSelected : t.bgSurface,
                        borderRadius: BorderRadius.circular(t.radiusMd),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(t.space2),
                        child: Row(
                          children: [
                            Icon(
                              item.parent.goalId != null
                                  ? Icons.flag_outlined
                                  : item.parent.isIndependent
                                  ? Icons.inbox_outlined
                                  : Icons.account_tree_outlined,
                              color: selected
                                  ? t.accentPrimary
                                  : t.textSecondary,
                              size: 18,
                            ),
                            SizedBox(width: t.space3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    item.detail,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.tabular(
                                      style.bodySmall!.copyWith(
                                        color: item.crossPeriod
                                            ? t.semanticOverdue
                                            : t.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected)
                              Icon(
                                Icons.check,
                                color: t.accentPrimary,
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    ),
  );
}
