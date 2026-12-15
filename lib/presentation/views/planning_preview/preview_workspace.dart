import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/platform/backup_file_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/repositories/planning_repository.dart';
import '../../../domain/services/planning_trial.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_actions.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'planning_empty.dart';
import 'preview_canvas.dart';
import 'preview_controller.dart';
import 'preview_create.dart';
import 'preview_inspector.dart';
import 'preview_node.dart';
import 'preview_source.dart';
import 'preview_toolbar.dart';

class PreviewWorkspace extends StatefulWidget {
  const PreviewWorkspace({
    super.key,
    required this.files,
    this.initial,
    this.repository,
    this.synchronized = false,
  });
  final BackupFileService files;
  final PlanningSnapshot? initial;
  final PlanningRepository? repository;
  final bool synchronized;
  @override
  State<PreviewWorkspace> createState() => _PreviewWorkspaceState();
}

class _PreviewWorkspaceState extends State<PreviewWorkspace> {
  late final _controller = PreviewController(
    widget.initial ?? PlanningTrial.example(),
    repository: widget.repository,
    synchronized: widget.synchronized,
  );
  bool _panel = true;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PreviewWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.synchronized && widget.initial != oldWidget.initial) {
      _controller.refresh(widget.initial!);
    }
  }

  Future<void> _source() async {
    final action = widget.synchronized
        ? PreviewSource.exportBackup
        : await choosePreviewSource(context, _controller);
    if (!mounted || action == null) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _busy = true);
    try {
      await applySource(context, _controller, action, widget.files);
    } on Object catch (e) {
      if (mounted) {
        final message = e is DomainException
            ? e.message
            : '无法读取，请使用 PlanTree 导出的 JSON 备份。';
        planningMessage(
          context,
          action == PreviewSource.exportBackup ? '导出失败，请检查文件权限。' : message,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _defer(TaskItem task) async {
    final c = _controller;
    final result = await showTargetPeriodPickerDialog(
      context,
      granularity: task.granularity,
      initialPeriodKey: const TaskLifecycleService().suggestedDeferTarget(
        task,
        c.data.today,
      ),
      today: c.data.today,
      title: '试用顺延',
      strictlyAfterPeriodKey: task.periodKey,
    );
    if (!mounted || result == null) return;
    c.defer(task, result);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(elevation: 0, content: Text('已顺延至 $result，原安排保留在时间树中。')),
      );
  }

  void _create(TreeDisplayNode? parent) => unawaited(
    _controller.data.isLocal
        ? openPlanningEditor(context, _controller, parent: parent)
        : showTrialComposer(context, _controller, parent: parent),
  );

  Widget _details({required bool sheet}) => PreviewInspector(
    controller: _controller,
    sheet: sheet,
    onCreate: _create,
    onDefer: _defer,
    onAction: (node, action) =>
        unawaited(performPlanningAction(context, _controller, node, action)),
    onClose: () {
      if (sheet) {
        Navigator.pop(context);
      } else {
        setState(() => _panel = false);
      }
    },
  );

  void _showDetails(bool wide) {
    if (wide) {
      setState(() => _panel = true);
      return;
    }
    final t = context.tokens;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: t.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusLg)),
        ),
        clipBehavior: Clip.hardEdge,
        builder: (_) => FractionallySizedBox(
          heightFactor: .82,
          child: SafeArea(child: _details(sheet: true)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = _controller;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: t.bgCanvas,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => LayoutBuilder(
            builder: (context, bounds) {
              final wide =
                  bounds.maxWidth >= (c.synchronized ? 840 : 960) &&
                  bounds.maxHeight >= 480;
              void open(TreeDisplayNode node) {
                c.select(node);
                _showDetails(wide);
              }

              final current = c.selected;
              return Stack(
                children: [
                  Column(
                    children: [
                      PreviewToolbar(
                        controller: c,
                        onSource: _source,
                        onAdd: () => _create(null),
                        onDetails: () {
                          if (wide && _panel) {
                            setState(() => _panel = false);
                          } else {
                            _showDetails(wide);
                          }
                        },
                        wide: wide,
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: c.projection.roots.isEmpty
                                  ? PlanningEmpty(
                                      controller: c,
                                      onSource: _source,
                                    )
                                  : c.graph
                                  ? PreviewCanvas(controller: c, onOpen: open)
                                  : PreviewList(controller: c, onOpen: open),
                            ),
                            if (wide && _panel) ...[
                              VerticalDivider(
                                width: t.borderWidth,
                                thickness: t.borderWidth,
                                color: t.borderSubtle,
                              ),
                              SizedBox(
                                width: 288,
                                child: _details(sheet: false),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!wide && bounds.maxHeight >= 460 && current != null)
                        PreviewSelectionBar(
                          current: current,
                          onOpen: () => _showDetails(false),
                        ),
                    ],
                  ),
                  if ((_busy || c.saving) &&
                      (ModalRoute.isCurrentOf(context) ?? true))
                    Positioned.fill(
                      child: AbsorbPointer(
                        child: ColoredBox(
                          color: t.bgSurface.withValues(alpha: .8),
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
