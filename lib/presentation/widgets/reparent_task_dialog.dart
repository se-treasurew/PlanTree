import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/parent_candidate.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_relation_service.dart';
import 'linear_surface_button.dart';
import 'parent_picker_option_row.dart';
import 'period_formatters.dart';

/// Distinguishes choosing the root option from dismissing the picker.
class ReparentChoice {
  const ReparentChoice(this.parentId);
  final String? parentId;
  bool changes(TaskItem task) => task.goalId != null || parentId != task.parentId;
}

typedef ParentRootOption = ({String label, bool selected});
Future<ReparentChoice?> showParentTaskPickerDialog(
  BuildContext context, {
  required Granularity childGranularity,
  required String childPeriodKey,
  required List<TaskItem> allLiveTasks,
  String? childId, String? currentParentId,
  ParentRootOption? rootOption,
  String title = '选择父任务',
  String? subtitle,
}) {
  return showDialog<ReparentChoice>(
    context: context,
    builder: (BuildContext _) => _ParentTaskPickerDialog(
      childGranularity: childGranularity,
      childPeriodKey: childPeriodKey,
      allLiveTasks: allLiveTasks,
      childId: childId,
      rootOption: rootOption,
      currentParentId: currentParentId,
      title: title,
      subtitle: subtitle,
    ),
  );
}

Future<ReparentChoice?> showReparentTaskDialog(
  BuildContext context, {
  required TaskItem task,
  required List<TaskItem> allLiveTasks,
}) {
  final String badge = PeriodFormatters.formatPeriodBadge(task.granularity, task.periodKey);
  return showParentTaskPickerDialog(
    context,
    childGranularity: task.granularity,
    childPeriodKey: task.periodKey,
    childId: task.id,
    currentParentId: task.parentId,
    allLiveTasks: allLiveTasks,
    title: '重新挂载父任务',
    rootOption: task.goalId == null ? null : (label: '移出长期目标，设为独立节点', selected: false),
    subtitle: '为「${task.title}」（$badge）选择上层父节点或设为独立根节点。',
  );
}

class _ParentTaskPickerDialog extends StatefulWidget {
  const _ParentTaskPickerDialog({
    required this.childGranularity,
    required this.childPeriodKey,
    required this.allLiveTasks,
    required this.childId,
    this.rootOption,
    required this.currentParentId,
    required this.title,
    required this.subtitle,
  });

  final Granularity childGranularity;
  final String childPeriodKey, title;
  final List<TaskItem> allLiveTasks;
  final String? childId, currentParentId, subtitle;
  final ParentRootOption? rootOption;

  @override
  State<_ParentTaskPickerDialog> createState() => _ParentTaskPickerDialogState();
}

class _ParentTaskPickerDialogState extends State<_ParentTaskPickerDialog> {
  static const TaskRelationService _relationService = TaskRelationService();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _showOthers = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _select(String? parentId) => Navigator.of(context).pop(ReparentChoice(parentId));

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touch = Theme.of(context).platform == TargetPlatform.android;
    final bool scrollAll = touch || MediaQuery.sizeOf(context).height < 500 ||
        MediaQuery.textScalerOf(context).scale(12) > 15;
    final bool isSearching = _query.trim().isNotEmpty;
    final ParentCandidateCatalog catalog = _relationService.buildParentCandidates(
      childGranularity: widget.childGranularity,
      childPeriodKey: widget.childPeriodKey,
      childId: widget.childId,
      currentParentId: widget.currentParentId,
      liveTasks: widget.allLiveTasks,
      searchQuery: _query,
    );
    final ParentCandidateEntry? currentSelection = catalog.currentSelection;
    final bool pinCurrent = !isSearching && !_showOthers && currentSelection != null && !currentSelection.isRecommended;
    final String badge = PeriodFormatters.formatPeriodBadge(widget.childGranularity, widget.childPeriodKey);

    return Dialog(
      insetPadding: touch ? EdgeInsets.all(tokens.space2) : null,
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Padding(
          padding: EdgeInsets.all(tokens.space4),
          child: _body(scrollAll, <Widget>[
              Text(widget.title, style: textTheme.titleLarge),
              SizedBox(height: tokens.space1),
              Text(widget.subtitle ?? '当前任务周期：$badge（优先展示匹配周期的待办上层任务）',
                  style: textTheme.bodySmall, maxLines: 3, overflow: TextOverflow.ellipsis),
              SizedBox(height: tokens.space3),
              TextField(
                key: const ValueKey<String>('parent_picker_search'),
                controller: _searchController,
                style: textTheme.bodySmall?.copyWith(color: tokens.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '搜索父任务标题或周期（自动含跨周期与已完成）…',
                  prefixIcon: Icon(Icons.search_rounded, size: 16, color: tokens.textMuted),
                  suffixIcon: _query.isEmpty
                      ? null
                      : GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () { _searchController.clear(); setState(() => _query = ''); },
                          child: Icon(Icons.close_rounded, size: 15, color: tokens.textMuted),
                        ),
                ),
                onChanged: (String v) => setState(() => _query = v),
              ),
              SizedBox(height: tokens.space2),
              if (scrollAll)
                ..._buildOptions(tokens, textTheme, catalog, isSearching, pinCurrent)
              else Flexible(child: ListView(
                shrinkWrap: true,
                children: _buildOptions(tokens, textTheme, catalog, isSearching, pinCurrent),
              )),
              SizedBox(height: tokens.space3),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '支持跨周期归因；跨期项会以「跨周期」标注',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
                    ),
                  ),
                  SizedBox(width: tokens.space2),
                  LinearSurfaceButton(label: '取消', touchTarget: touch, onTap: () => Navigator.of(context).pop()),
                ],
              ),
          ]),
        ),
      ),
    );
  }

  Widget _body(bool scrollAll, List<Widget> children) => scrollAll
      ? ListView(padding: EdgeInsets.zero, shrinkWrap: true, children: children)
      : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  List<Widget> _buildOptions(
    AppTokens tokens,
    TextTheme textTheme,
    ParentCandidateCatalog catalog,
    bool isSearching,
    bool pinCurrent,
  ) {
    final TextStyle? mutedStyle = textTheme.bodySmall?.copyWith(color: tokens.textMuted);
    return <Widget>[
      if (!isSearching)
        ParentPickerOptionRow(
          key: const ValueKey<String>('reparent_option_root'),
          plainLabel: widget.rootOption?.label ?? '无父任务（设为独立根节点）',
          selected: widget.rootOption?.selected ?? (widget.currentParentId == null),
          onTap: () => _select(null),
        ),
      if (pinCurrent) ...<Widget>[
        const ParentPickerSectionHeader(title: '当前已关联'),
        _entryRow(catalog.currentSelection!),
      ],
      if (catalog.recommended.isNotEmpty) ...<Widget>[
        ParentPickerSectionHeader(title: isSearching ? '当前周期匹配' : '当前周期可用', count: catalog.recommended.length),
        ...catalog.recommended.map(_entryRow),
      ] else if (!isSearching)
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.space2),
          child: Text(
            catalog.otherCandidates.isEmpty ? '当前没有可用的更粗粒度父任务。' : '当前周期暂无待办上层任务，可展开下方其他周期或直接搜索。',
            style: mutedStyle,
          ),
        ),
      if (!isSearching && catalog.otherCandidates.isNotEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.space1),
          child: Align(
            alignment: Alignment.centerLeft,
            child: LinearSurfaceButton(
              key: const ValueKey<String>('parent_picker_toggle_others'),
              compact: true,
              icon: _showOthers ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              label: _showOthers ? '收起其他周期与已完成' : '显示其他周期与已完成 (${catalog.otherCandidates.length})',
              onTap: () => setState(() => _showOthers = !_showOthers),
            ),
          ),
        ),
      if ((isSearching || _showOthers) && catalog.otherCandidates.isNotEmpty) ...<Widget>[
        ParentPickerSectionHeader(title: isSearching ? '其他周期 / 已结束匹配' : '其他周期 / 已结束', count: catalog.otherCandidates.length),
        ...catalog.otherCandidates.map(_entryRow),
      ],
      if (isSearching && catalog.recommended.isEmpty && catalog.otherCandidates.isEmpty)
        Padding(padding: EdgeInsets.symmetric(vertical: tokens.space3), child: Text('未找到匹配的合法父任务。', style: mutedStyle)),
    ];
  }

  Widget _entryRow(ParentCandidateEntry entry) {
    return ParentPickerOptionRow(
      key: ValueKey<String>('reparent_option_${entry.task.id}'),
      entry: entry,
      selected: widget.currentParentId == entry.task.id,
      onTap: () => _select(entry.task.id),
    );
  }
}
