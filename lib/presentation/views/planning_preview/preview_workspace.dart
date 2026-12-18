import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/platform/backup_file_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/repositories/planning_repository.dart';
import '../../../domain/services/planning_trial.dart';
import 'planning_actions.dart';
import 'planning_dialog.dart';
import 'planning_empty.dart';
import 'preview_canvas.dart';
import 'preview_controller.dart';
import 'preview_create.dart';
import 'preview_inspector.dart';
import 'preview_node.dart';
import 'preview_source.dart';
import 'preview_toolbar.dart';
import 'workspace_create_menu.dart';
import 'workspace_gestures.dart';
import 'workspace_selection_panel.dart';
import 'workspace_toolbar.dart';

class PreviewWorkspace extends StatefulWidget {
  const PreviewWorkspace({
    super.key,
    required this.files,
    this.initial,
    this.repository,
    this.synchronized = false,
    this.workspaceController,
  });
  final BackupFileService files;
  final PlanningSnapshot? initial;
  final PlanningRepository? repository;
  final bool synchronized;
  final WorkspaceTreeController? workspaceController;
  @override
  State<PreviewWorkspace> createState() => _PreviewWorkspaceState();
}

class _PreviewWorkspaceState extends State<PreviewWorkspace> {
  late final _controller =
      widget.workspaceController ??
      PreviewController(
        widget.initial ?? PlanningTrial.example(),
        repository: widget.repository,
        synchronized: widget.synchronized,
      );
  bool _panel = true;
  bool _busy = false;

  @override
  void dispose() {
    if (widget.workspaceController == null) _controller.dispose();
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

  void _create(TreeDisplayNode? parent) => unawaited(
    _controller.data.isTrial
        ? showTrialComposer(context, _controller, parent: parent)
        : createWorkspaceTask(context, _controller, parent: parent),
  );

  Widget _details({required bool sheet}) => PreviewInspector(
    controller: _controller,
    sheet: sheet,
    onCreate: _create,
    onDefer: (task) => deferTrial(context, _controller, task),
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
    unawaited(
      showPlanningSheet(context, _controller, () => _details(sheet: true)),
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

              void toggleDetails() {
                if (wide && _panel) {
                  setState(() => _panel = false);
                } else {
                  _showDetails(wide);
                }
              }

              final current = c.selected;
              return Stack(
                children: [
                  Column(
                    children: [
                      if (c is WorkspaceTreeController)
                        WorkspaceToolbar(
                          bounds: bounds,
                          controller: c,
                          onAdd: () => _create(null),
                          onDetails: toggleDetails,
                          wide: wide,
                        )
                      else
                        PreviewToolbar(
                          controller: c,
                          onSource: _source,
                          onAdd: () => _create(null),
                          onDetails: toggleDetails,
                          wide: wide,
                        ),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: WorkspaceCanvasArea(
                                controller: c,
                                child: c.projection.roots.isEmpty
                                    ? PlanningEmpty(
                                        controller: c,
                                        onSource: _source,
                                      )
                                    : c.graph
                                    ? PreviewCanvas(
                                        controller: c,
                                        onOpen: open,
                                        wide: wide,
                                      )
                                    : PreviewList(controller: c, onOpen: open),
                              ),
                            ),
                            if (wide && _panel) ...[
                              VerticalDivider(
                                width: t.borderWidth,
                                thickness: t.borderWidth,
                                color: t.borderSubtle,
                              ),
                              SizedBox(
                                width: 288,
                                child:
                                    c is WorkspaceTreeController &&
                                        c.editor.multi
                                    ? WorkspaceSelectionPanel(controller: c)
                                    : _details(sheet: false),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!wide &&
                          bounds.maxHeight >= 460 &&
                          current != null &&
                          !(c is WorkspaceTreeController && c.editor.multi))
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
