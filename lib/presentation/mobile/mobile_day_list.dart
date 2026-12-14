import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';

class MobileDayList extends StatelessWidget {
  const MobileDayList({
    super.key,
    required this.day,
    required this.all,
    required this.scheduled,
    required this.groupSchedule,
    required this.overdue,
    required this.row,
  });

  final String day;
  final List<TaskItem> all;
  final List<TaskItem> scheduled;
  final bool groupSchedule;
  final Widget Function(bool inline) overdue;
  final Widget Function(TaskItem) row;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final List<TaskItem> active = all
        .where((TaskItem task) => task.isTodo)
        .toList();
    final List<TaskItem> first = groupSchedule
        ? active.where((TaskItem task) => !task.isScheduled).toList()
        : active;
    final List<TaskItem> activeScheduled = scheduled
        .where((TaskItem task) => task.isTodo)
        .toList();
    final List<TaskItem> finished = all
        .where((TaskItem task) => !task.isTodo)
        .toList();
    final TextStyle? heading = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: tokens.textSecondary);
    Widget label(String text, {int? count}) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space1,
        vertical: tokens.space2,
      ),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(text, style: heading)),
          if (count != null)
            Text(
              '$count',
              style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall!),
            ),
        ],
      ),
    );
    final taskSliver = SliverPadding(
      padding: EdgeInsets.fromLTRB(
        tokens.space3,
        tokens.space1,
        tokens.space3,
        tokens.space3,
      ),
      sliver: SliverMainAxisGroup(
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: label(groupSchedule ? '待排期' : '当日任务', count: first.length),
          ),
          if (first.isEmpty)
            SliverToBoxAdapter(
              child: label(
                groupSchedule
                    ? '暂无待排期任务'
                    : (all.isEmpty ? '当前周期暂无任务' : '暂无待办任务'),
              ),
            ),
          SliverList.builder(
            itemCount: first.length,
            itemBuilder: (BuildContext context, int index) => row(first[index]),
          ),
          if (groupSchedule && activeScheduled.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(
              child: label('已排期', count: activeScheduled.length),
            ),
            SliverList.builder(
              itemCount: activeScheduled.length,
              itemBuilder: (BuildContext context, int index) =>
                  row(activeScheduled[index]),
            ),
          ],
          if (finished.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(
              child: label('已完成 / 已取消', count: finished.length),
            ),
            SliverList.builder(
              itemCount: finished.length,
              itemBuilder: (BuildContext context, int index) =>
                  row(finished[index]),
            ),
          ],
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        // A pinned overdue list needs space for both 48dp controls and
        // the current tasks. On short screens use a single scroll surface.
        final inline = bounds.maxHeight < tokens.touchTargetMin * 4;
        final list = CustomScrollView(
          key: PageStorageKey<String>('mobile_day_$day'),
          slivers: [
            if (inline) SliverToBoxAdapter(child: overdue(true)),
            taskSliver,
          ],
        );
        if (inline) return list;
        return Column(
          children: [
            Expanded(child: list),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (bounds.maxHeight * 0.55).clamp(
                  tokens.touchTargetMin + tokens.borderWidth,
                  308.0,
                ),
              ),
              child: overdue(false),
            ),
          ],
        );
      },
    );
  }
}
