part of 'mobile_day_controls.dart';

class _UpperGoals extends ConsumerWidget {
  const _UpperGoals({required this.date, required this.today});
  final DateTime date, today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme type = Theme.of(context).textTheme;
    final sections = ref.watch(dayUpperReferenceSectionsProvider);
    final collapsed = ref.watch(dayReferenceCollapsedSectionsProvider);
    final controller = ref.read(dayReferenceCollapsedSectionsProvider.notifier);
    final workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: tokens.space4,
              end: tokens.space1,
            ),
            child: Row(
              children: [
                Expanded(child: Text('上层目标', style: type.titleLarge)),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: '关闭上层目标',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Divider(height: tokens.borderWidth, color: tokens.borderSubtle),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(tokens.space3),
              children: [
                for (final section in sections) ...[
                  _UpperHeading(
                    section: section,
                    collapsed: collapsed.contains(section.granularity),
                    onToggle: () => controller.toggle(section.granularity),
                    onCreate: () {
                      controller.expand(section.granularity);
                      unawaited(
                        workflow.openCreateDialog(
                          initialGranularity: section.granularity,
                          initialPeriodKey: section.periodKey,
                        ),
                      );
                    },
                  ),
                  if (!collapsed.contains(section.granularity)) ...[
                    if (section.tasks.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: tokens.space2,
                          left: tokens.space2,
                        ),
                        child: Text('当前周期暂无任务', style: type.bodySmall),
                      ),
                    for (final task in section.tasks)
                      MobileTaskRow(
                        key: ValueKey(task.id),
                        task: task,
                        anchorDate: date,
                        today: today,
                        onOpenRelations: () =>
                            showMobileTaskRelations(context, task, today),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UpperHeading extends StatelessWidget {
  const _UpperHeading({
    required this.section,
    required this.collapsed,
    required this.onToggle,
    required this.onCreate,
  });
  final UpperReferenceSection section;
  final bool collapsed;
  final VoidCallback onToggle, onCreate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final Granularity g = section.granularity;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            expanded: !collapsed,
            button: true,
            child: InkWell(
              key: ValueKey('mobile_upper_toggle_${g.name}'),
              onTap: onToggle,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: tokens.touchTargetMin),
                child: Row(
                  children: [
                    Icon(
                      collapsed ? Icons.chevron_right : Icons.expand_more,
                      size: 18,
                      color: tokens.textSecondary,
                    ),
                    SizedBox(width: tokens.space1),
                    Expanded(
                      child: Text(
                        '${g.label}任务 · ${section.periodKey}',
                        style: AppTheme.tabular(type.titleSmall!),
                      ),
                    ),
                    Text(
                      '${section.tasks.length}',
                      style: AppTheme.tabular(type.labelMedium!),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          key: ValueKey('mobile_upper_add_${g.name}'),
          tooltip: '新建${g.label}任务',
          icon: const Icon(Icons.add),
          onPressed: onCreate,
        ),
      ],
    );
  }
}
