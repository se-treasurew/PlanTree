import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/parent_candidate.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_relation_service.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';
import 'period_picker_dialog.dart';
import 'reparent_task_dialog.dart';
import 'task_editor_fields.dart';
import 'task_schedule_fields.dart';

export 'task_editor_fields.dart' show TaskEditorResult;

/// Shared Create / Edit dialog supporting all 4 granularities in Create mode
/// and enforcing immutable granularity in Edit mode.
Future<TaskEditorResult?> showTaskEditorDialog(
  BuildContext context, {
  required DateTime anchorDate,
  required DateTime today,
  required List<TaskItem> allLiveTasks,
  TaskItem? existingTask,
  Granularity initialGranularity = Granularity.day,
  String? initialPeriodKey,
  String? initialParentId,
  int? initialStartMinute,
  int? initialEndMinute,
}) {
  return showDialog<TaskEditorResult>(
    context: context,
    builder: (BuildContext _) => _TaskEditorDialog(
      anchorDate: anchorDate,
      today: today,
      allLiveTasks: allLiveTasks,
      existingTask: existingTask,
      initialGranularity: existingTask?.granularity ?? initialGranularity,
      initialPeriodKey: existingTask?.periodKey ??
          initialPeriodKey ??
          initialGranularity.periodKeyForDate(anchorDate),
      initialParentId: existingTask?.parentId ?? initialParentId,
      initialStartMinute: existingTask?.startMinute ?? initialStartMinute,
      initialEndMinute: existingTask?.endMinute ?? initialEndMinute,
    ),
  );
}

class _TaskEditorDialog extends StatefulWidget {
  const _TaskEditorDialog({
    required this.anchorDate,
    required this.today,
    required this.allLiveTasks,
    required this.existingTask,
    required this.initialGranularity,
    required this.initialPeriodKey,
    required this.initialParentId,
    required this.initialStartMinute,
    required this.initialEndMinute,
  });

  final DateTime anchorDate, today;
  final List<TaskItem> allLiveTasks;
  final TaskItem? existingTask;
  final Granularity initialGranularity;
  final String initialPeriodKey;
  final String? initialParentId;
  final int? initialStartMinute, initialEndMinute;

  @override
  State<_TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends State<_TaskEditorDialog> {
  static const TaskRelationService _relationService = TaskRelationService();
  late final TextEditingController _titleController, _noteController;
  late Granularity _granularity;
  late String _periodKey;
  String? _parentId, _errorText;
  int? _startMinute, _endMinute, _remindOffsetMinutes;

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.existingTask?.title ?? '');
    _noteController = TextEditingController(text: widget.existingTask?.note ?? '');
    _granularity = widget.initialGranularity;
    _periodKey = widget.initialPeriodKey;
    _parentId = widget.initialParentId;
    _startMinute = widget.initialStartMinute;
    _endMinute = widget.initialEndMinute;
    _remindOffsetMinutes = widget.existingTask?.remindOffsetMinutes;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  ParentCandidateCatalog _buildParentCatalog() => _relationService.buildParentCandidates(
        childGranularity: _granularity,
        childPeriodKey: _periodKey,
        childId: widget.existingTask?.id,
        currentParentId: _parentId,
        liveTasks: widget.allLiveTasks,
      );

  void _changeGranularity(Granularity next) {
    if (_isEditing || _granularity == next) return;
    setState(() {
      _granularity = next;
      _periodKey = next.periodKeyForDate(widget.anchorDate);
      if (next != Granularity.day) {
        _startMinute = null; _endMinute = null; _remindOffsetMinutes = null;
      }
      if (_buildParentCatalog().currentSelection == null) _parentId = null;
    });
  }

  Future<void> _pickPeriod() async {
    final String? picked = await showTargetPeriodPickerDialog(
      context, granularity: _granularity, initialPeriodKey: _periodKey,
      today: widget.today, title: '选择${_granularity.label}周期',
    );
    if (picked != null && mounted) setState(() => _periodKey = picked);
  }

  Future<void> _pickParent() async {
    final ReparentChoice? choice = await showParentTaskPickerDialog(
      context, childGranularity: _granularity, childPeriodKey: _periodKey,
      childId: widget.existingTask?.id, currentParentId: _parentId, allLiveTasks: widget.allLiveTasks,
    );
    if (choice != null && mounted) setState(() => _parentId = choice.parentId);
  }

  void _submit() {
    final String trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) { setState(() => _errorText = '请输入任务标题'); return; }
    final String rawNote = _noteController.text.trim();
    final bool hadSchedule = widget.existingTask?.isScheduled ?? false;
    Navigator.of(context).pop(
      TaskEditorResult(
        title: trimmed, note: rawNote.isEmpty ? null : rawNote, granularity: _granularity, periodKey: _periodKey,
        parentId: _buildParentCatalog().currentSelection?.task.id, startMinute: _startMinute,
        endMinute: _endMinute, remindOffsetMinutes: _remindOffsetMinutes, clearedSchedule: hadSchedule && _startMinute == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ParentCandidateCatalog parentCatalog = _buildParentCatalog();
    final ParentCandidateEntry? selectedParent = parentCatalog.currentSelection;

    return Dialog(
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(_isEditing ? '编辑任务' : '新建任务', style: textTheme.titleLarge),
              SizedBox(height: tokens.space3),
              TaskGranularityField(isEditing: _isEditing, granularity: _granularity, onSelect: _changeGranularity),
              SizedBox(height: tokens.space3),
              Row(
                children: <Widget>[
                  Text('周期', style: textTheme.bodySmall),
                  SizedBox(width: tokens.space3),
                  LinearSurfaceButton(
                    key: const ValueKey<String>('editor_period_picker'),
                    icon: Icons.calendar_today_outlined,
                    label: PeriodFormatters.formatPeriodBadge(_granularity, _periodKey),
                    compact: true,
                    onTap: _pickPeriod,
                  ),
                ],
              ),
              SizedBox(height: tokens.space3),
              TextField(
                key: const ValueKey<String>('editor_title_input'),
                controller: _titleController, autofocus: true, style: textTheme.bodyMedium,
                decoration: InputDecoration(hintText: '任务标题（必填）', errorText: _errorText),
                onChanged: (_) { if (_errorText != null) setState(() => _errorText = null); },
                onSubmitted: (_) => _submit(),
              ),
              SizedBox(height: tokens.space3),
              TextField(
                key: const ValueKey<String>('editor_note_input'),
                controller: _noteController, maxLines: 3, minLines: 2,
                style: textTheme.bodySmall?.copyWith(color: tokens.textPrimary),
                decoration: const InputDecoration(hintText: '备注（可选）'),
              ),
              if (_granularity != Granularity.year) ...<Widget>[
                SizedBox(height: tokens.space3),
                TaskParentSelectorField(
                  selectedEntry: selectedParent,
                  recommendedCount: parentCatalog.recommended.length,
                  totalCandidateCount: parentCatalog.all.length,
                  onPick: _pickParent,
                  onClear: selectedParent == null ? null : () => setState(() => _parentId = null),
                ),
              ],
              if (_granularity == Granularity.day) ...<Widget>[
                SizedBox(height: tokens.space3),
                TaskScheduleFields(
                  startMinute: _startMinute, endMinute: _endMinute, remindOffsetMinutes: _remindOffsetMinutes,
                  onChanged: (int? s, int? e, int? r) => setState(() { _startMinute = s; _endMinute = e; _remindOffsetMinutes = r; }),
                ),
              ],
              SizedBox(height: tokens.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  LinearSurfaceButton(key: const ValueKey<String>('editor_cancel_button'), label: '取消', onTap: () => Navigator.of(context).pop()),
                  SizedBox(width: tokens.space2),
                  LinearSurfaceButton(key: const ValueKey<String>('editor_save_button'), label: _isEditing ? '保存' : '创建', isPrimary: true, onTap: _submit),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
