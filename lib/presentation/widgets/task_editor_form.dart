import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/parent_candidate.dart';
import '../../domain/models/task_color.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_relation_service.dart';
import 'period_picker_dialog.dart';
import 'reparent_task_dialog.dart';
import 'task_editor_color_field.dart';
import 'task_editor_fields.dart';
import 'task_editor_layout.dart';
import 'task_editor_period_field.dart';
import 'task_editor_text_fields.dart';
import 'task_schedule_fields.dart';

class TaskEditorForm extends StatefulWidget {
  const TaskEditorForm({
    super.key,
    required this.fullScreen,
    required this.anchorDate,
    required this.today,
    required this.allLiveTasks,
    required this.existingTask,
    required this.initialGranularity,
    required this.initialPeriodKey,
    required this.initialParentId,
    required this.initialStartMinute,
    required this.initialEndMinute,
    this.onSave,
    this.taskColorUnavailableReason,
  });

  final bool fullScreen;
  final DateTime anchorDate, today;
  final List<TaskItem> allLiveTasks;
  final TaskItem? existingTask;
  final Granularity initialGranularity;
  final String initialPeriodKey;
  final String? initialParentId;
  final int? initialStartMinute, initialEndMinute;
  final Future<bool> Function(BuildContext, TaskEditorResult)? onSave;
  final String? taskColorUnavailableReason;

  @override
  State<TaskEditorForm> createState() => _TaskEditorFormState();
}

class _TaskEditorFormState extends State<TaskEditorForm> {
  static const TaskRelationService _relationService = TaskRelationService();
  late final TextEditingController _titleController, _noteController;
  final FocusNode _titleFocus = FocusNode();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late Granularity _granularity;
  late String _periodKey;
  String? _parentId, _errorText;
  TaskColor? _color;
  int? _startMinute, _endMinute, _remindOffsetMinutes;
  bool _saving = false;
  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.existingTask?.title ?? '',
    );
    _noteController = TextEditingController(
      text: widget.existingTask?.note ?? '',
    );
    _granularity = widget.initialGranularity;
    _periodKey = widget.initialPeriodKey;
    _parentId = widget.initialParentId;
    _color = widget.existingTask?.color;
    _startMinute = widget.initialStartMinute;
    _endMinute = widget.initialEndMinute;
    _remindOffsetMinutes = widget.existingTask?.remindOffsetMinutes;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  ParentCandidateCatalog _buildParentCatalog() =>
      _relationService.buildParentCandidates(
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
        _startMinute = _endMinute = _remindOffsetMinutes = null;
      }
      if (_buildParentCatalog().currentSelection == null) _parentId = null;
    });
  }

  Future<void> _pickPeriod() async {
    final String? picked = await showTargetPeriodPickerDialog(
      context,
      granularity: _granularity,
      initialPeriodKey: _periodKey,
      today: widget.today,
      title: '选择${_granularity.label}周期',
    );
    if (picked != null && mounted) setState(() => _periodKey = picked);
  }

  Future<void> _pickParent() async {
    final ReparentChoice? choice = await showParentTaskPickerDialog(
      context,
      childGranularity: _granularity,
      childPeriodKey: _periodKey,
      childId: widget.existingTask?.id,
      rootOption: widget.existingTask?.goalId == null ? null : (label: '保留原长期目标', selected: _parentId == null),
      currentParentId: _parentId,
      allLiveTasks: widget.allLiveTasks,
    );
    if (choice != null && mounted) setState(() => _parentId = choice.parentId);
  }

  Future<void> _submit() async {
    if (_saving) return;
    final String trimmed = _titleController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = '请输入任务标题');
      if (widget.fullScreen) _titleFocus.requestFocus();
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final String rawNote = _noteController.text.trim();
    final bool hadSchedule = widget.existingTask?.isScheduled ?? false;
    final TaskEditorResult result = TaskEditorResult(
      title: trimmed,
      note: rawNote.isEmpty ? null : rawNote,
      granularity: _granularity,
      periodKey: _periodKey,
      parentId: _isEditing
          ? _parentId
          : _buildParentCatalog().currentSelection?.task.id,
      startMinute: _startMinute,
      endMinute: _endMinute,
      remindOffsetMinutes: _remindOffsetMinutes,
      clearedSchedule: hadSchedule && _startMinute == null,
      color: _color,
    );
    final onSave = widget.onSave;
    if (onSave != null) {
      FocusScope.of(context).unfocus();
      setState(() => _saving = true);
      try {
        if (!await onSave(context, result)) return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final ParentCandidateCatalog parentCatalog = _buildParentCatalog();
    final ParentCandidateEntry? selectedParent = parentCatalog.currentSelection;
    return TaskEditorLayout(
      fullScreen: widget.fullScreen,
      title: _isEditing ? '编辑任务' : '新建任务',
      submitLabel: _isEditing ? '保存' : '创建',
      onSubmit: _submit,
      formKey: _formKey,
      saving: _saving,
      fields: <Widget>[
        TaskGranularityField(
          isEditing: _isEditing,
          granularity: _granularity,
          onSelect: _changeGranularity,
          touchTarget: widget.fullScreen,
        ),
        SizedBox(height: tokens.space3),
        TaskEditorPeriodField(
          granularity: _granularity,
          periodKey: _periodKey,
          touchTarget: widget.fullScreen,
          onPick: _pickPeriod,
        ),
        SizedBox(height: tokens.space3),
        TaskEditorTextFields(
          touchTarget: widget.fullScreen,
          titleController: _titleController,
          noteController: _noteController,
          titleFocus: _titleFocus,
          autofocus: !widget.fullScreen || !_isEditing,
          titleError: _errorText,
          titleAction: widget.fullScreen ? TextInputAction.next : null,
          onTitleChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
          onTitleSubmitted: widget.fullScreen ? null : (_) => _submit(),
        ),
        SizedBox(height: tokens.space3),
        TaskEditorColorField(
          color: _color,
          unavailableReason: widget.taskColorUnavailableReason,
          touchTarget: widget.fullScreen,
          onChanged: (TaskColor? color) => setState(() => _color = color),
        ),
        if (_granularity != Granularity.year) ...<Widget>[
          SizedBox(height: tokens.space3),
          TaskParentSelectorField(
            selectedEntry: selectedParent,
            linkedToGoal: widget.existingTask?.goalId != null,
            recommendedCount: parentCatalog.recommended.length,
            totalCandidateCount: parentCatalog.all.length,
            onPick: _pickParent,
            onClear: selectedParent == null
                ? null
                : () => setState(() => _parentId = null),
            touchTarget: widget.fullScreen,
          ),
        ],
        if (_granularity == Granularity.day) ...<Widget>[
          SizedBox(height: tokens.space3),
          TaskScheduleFields(
            startMinute: _startMinute,
            endMinute: _endMinute,
            remindOffsetMinutes: _remindOffsetMinutes,
            touchTarget: widget.fullScreen,
            onChanged: (int? s, int? e, int? r) => setState(() {
              _startMinute = s;
              _endMinute = e;
              _remindOffsetMinutes = r;
            }),
          ),
        ],
      ],
    );
  }
}
