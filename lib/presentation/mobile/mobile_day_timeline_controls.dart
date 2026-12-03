part of 'mobile_day_timeline.dart';

class _TimelineToolbar extends StatelessWidget {
  const _TimelineToolbar({
    required this.selected,
    required this.onCreate,
    required this.onPick,
    required this.onEdit,
    required this.onUnschedule,
  });

  final TaskItem? selected;
  final VoidCallback onCreate;
  final VoidCallback? onPick;
  final ValueChanged<TaskItem> onEdit;
  final ValueChanged<TaskItem> onUnschedule;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TaskItem? task = selected;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: tokens.space3),
              child: task == null
                  ? Text(
                      '00:00–24:00',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.titleSmall!,
                      ),
                    )
                  : _SelectedTaskDescription(task: task),
            ),
          ),
          if (task != null) ...<Widget>[
            IconButton(
              tooltip: '编辑排期任务',
              onPressed: () => onEdit(task),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: '取消排期',
              onPressed: () => onUnschedule(task),
              icon: const Icon(Icons.event_busy_outlined),
            ),
          ],
          IconButton(
            tooltip: '浏览已排期任务',
            onPressed: onPick,
            icon: const Icon(Icons.list_alt_outlined),
          ),
          IconButton(
            tooltip: '新建排期任务',
            color: tokens.accentPrimary,
            onPressed: onCreate,
            icon: const Icon(Icons.add_alarm_outlined),
          ),
        ],
      ),
    );
  }
}

class _SelectedTaskDescription extends StatelessWidget {
  const _SelectedTaskDescription({required this.task});

  final TaskItem task;

  @override
  Widget build(BuildContext context) {
    final TextTheme type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          PeriodFormatters.formatScheduleRange(
            task.startMinute!,
            task.endMinute!,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(type.labelSmall!),
        ),
      ],
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({
    super.key,
    required this.label,
    required this.onEdit,
    required this.onStart,
    required this.onMove,
    required this.onFinish,
    required this.onCancel,
  });

  final String label;
  final VoidCallback onEdit;
  final ValueChanged<double>? onStart;
  final ValueChanged<double> onMove;
  final VoidCallback onFinish;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool draggable = onStart != null;
    return Semantics(
      label: '调整$label时间',
      hint: draggable ? '上下拖动或打开编辑' : '打开编辑',
      button: true,
      onTap: onEdit,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onEdit,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: draggable
            ? (DragStartDetails details) => onStart!(details.globalPosition.dy)
            : null,
        onVerticalDragUpdate: draggable
            ? (DragUpdateDetails details) => onMove(details.globalPosition.dy)
            : null,
        onVerticalDragEnd: draggable ? (_) => onFinish() : null,
        onVerticalDragCancel: draggable ? onCancel : null,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgSelected,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: tokens.accentPrimary,
                width: tokens.borderWidth,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.space1),
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: tokens.accentPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> _showTimelineTasks(BuildContext context, List<TaskItem> tasks) {
  final AppTokens tokens = context.tokens;
  final List<TimelineBlockLayout> scheduled = _layout.layoutBlocks(tasks);
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    backgroundColor: tokens.bgSurface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
    ),
    builder: (BuildContext sheetContext) => SafeArea(
      top: false,
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: scheduled.length,
        itemBuilder: (BuildContext context, int index) {
          final TimelineBlockLayout block = scheduled[index];
          return ListTile(
            title: Text(block.task.title),
            subtitle: Text(
              PeriodFormatters.formatScheduleRange(
                block.startMinute,
                block.endMinute,
              ),
              style: AppTheme.tabular(Theme.of(context).textTheme.labelSmall!),
            ),
            onTap: () => Navigator.of(sheetContext).pop(block.task.id),
          );
        },
      ),
    ),
  );
}
