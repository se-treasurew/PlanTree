import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'workspace_edit_workflow.dart';

const _commands = {
  CanvasAlignment.left: (Icons.align_horizontal_left, '左对齐'),
  CanvasAlignment.centerX: (Icons.align_horizontal_center, '水平居中'),
  CanvasAlignment.right: (Icons.align_horizontal_right, '右对齐'),
  CanvasAlignment.top: (Icons.align_vertical_top, '顶对齐'),
  CanvasAlignment.centerY: (Icons.align_vertical_center, '垂直居中'),
  CanvasAlignment.bottom: (Icons.align_vertical_bottom, '底对齐'),
};

/// The palette lives in the viewport, not in the zoomed scene. Its fractional
/// position keeps the handle reachable when the inspector opens or rotates.
class WorkspaceFloatingTools extends StatefulWidget {
  const WorkspaceFloatingTools({super.key, required this.controller});
  final WorkspaceTreeController controller;

  @override
  State<WorkspaceFloatingTools> createState() => _WorkspaceFloatingToolsState();
}

class _WorkspaceFloatingToolsState extends State<WorkspaceFloatingTools> {
  FractionalOffset _position = FractionalOffset.topRight;
  bool? _expanded;

  void _move(Offset delta, Size viewport, Size bar) {
    double shift(double value, double pixels, double available) =>
        available <= 0 ? value : (value + pixels / available).clamp(0.0, 1.0);
    setState(() {
      _position = FractionalOffset(
        shift(_position.dx, delta.dx, viewport.width - bar.width),
        shift(_position.dy, delta.dy, viewport.height - bar.height),
      );
    });
  }

  Future<void> _align(BuildContext button) async {
    final c = widget.controller;
    final selection = c.layout.selection;
    if (selection.length < 2) {
      planningMessage(context, '点「多选」选中至少两张卡片，再选择对齐方式。');
      return;
    }
    final box = button.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final bottom = box.localToGlobal(
      Offset(0, box.size.height),
      ancestor: overlay,
    );
    final t = context.tokens;
    final board = c.layout.board;
    final axis = await showMenu<CanvasAlignment>(
      context: context,
      position: RelativeRect.fromRect(
        bottom & Size(box.size.width, 0),
        Offset.zero & overlay.size,
      ),
      elevation: 0,
      color: t.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusLg),
        side: BorderSide(color: t.borderStrong, width: t.borderWidth),
      ),
      items: [
        for (final entry in _commands.entries)
          PopupMenuItem(
            value: entry.key,
            height: t.touchTargetMin,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: t.space2,
              children: [Icon(entry.value.$1, size: 18), Text(entry.value.$2)],
            ),
          ),
      ],
    );
    if (!mounted || axis == null) return;
    if (board != c.layout.board || !setEquals(selection, c.layout.selection)) {
      planningMessage(context, '选区已变化，请重新选择。');
      return;
    }
    final message = await c.layout.align(
      axis,
      confirmOverlap: () => confirmPlanningAction(
        context,
        title: '对齐后卡片会重叠',
        message: '部分卡片会互相遮挡。可以在对齐后撤销，或用搜索定位被遮挡的卡片。',
        confirm: '仍然对齐',
      ),
    );
    if (!mounted) return;
    c.editor.focus.requestFocus();
    if (message != null) planningMessage(context, message);
  }

  void _parent() {
    final c = widget.controller;
    final task = c.selected?.task;
    if (c.editor.multi || task != null) {
      runWorkspaceEdit(
        context,
        c,
        EditKind.reparent,
        only: c.editor.multi ? null : task!.id,
      );
    } else {
      planningMessage(context, '请先选中一张任务卡片，再搜索上级。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = widget.controller;
    final layout = c.layout;
    return ListenableBuilder(
      listenable: Listenable.merge([layout.link, layout.motion]),
      builder: (context, child) =>
          Offstage(offstage: layout.dragging, child: child),
      child: Padding(
        padding: EdgeInsets.all(t.space2),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final touch =
                Theme.of(context).platform == TargetPlatform.android ||
                constraints.maxWidth < 600;
            final open = _expanded ?? !touch;
            final vertical =
                constraints.maxWidth < 600 &&
                constraints.maxHeight >= t.touchTargetMin * 4 + t.space1 * 5;
            final labels =
                (vertical || constraints.maxWidth >= 360) &&
                MediaQuery.textScalerOf(context).scale(12) <= 15;
            final icons = !vertical || !labels;
            return Align(
              alignment: _position,
              child: Builder(
                builder: (bar) => GestureDetector(
                  onPanUpdate: (d) =>
                      _move(d.delta, constraints.biggest, bar.size!),
                  child: DecoratedBox(
                    key: const ValueKey('canvas-tools'),
                    decoration: BoxDecoration(
                      color: t.bgSurface,
                      borderRadius: BorderRadius.circular(t.radiusLg),
                      border: Border.all(
                        color: t.borderStrong,
                        width: t.borderWidth,
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(t.space1),
                      child: Flex(
                        direction: vertical ? Axis.vertical : Axis.horizontal,
                        mainAxisSize: MainAxisSize.min,
                        spacing: t.space1,
                        children: [
                          LinearSurfaceButton(
                            key: const ValueKey('tools-toggle'),
                            icon: open
                                ? Icons.drag_indicator
                                : Icons.handyman_outlined,
                            tooltip: open ? '拖动工具条，点击收起' : '展开布局工具',
                            isActive: !open && layout.snapToGrid,
                            touchTarget: touch,
                            compact: true,
                            onTap: () => setState(() => _expanded = !open),
                          ),
                          if (open) ...[
                            LinearSurfaceButton(
                              key: const ValueKey('tools-grid'),
                              icon: icons ? Icons.grid_4x4 : null,
                              label: labels ? '吸附' : null,
                              tooltip: layout.snapToGrid
                                  ? '关闭网格吸附'
                                  : '开启网格吸附（16 像素）',
                              compact: true,
                              touchTarget: touch,
                              isActive: layout.snapToGrid,
                              onTap: layout.ready ? layout.toggleGrid : null,
                            ),
                            Builder(
                              builder: (button) => LinearSurfaceButton(
                                key: const ValueKey('tools-align'),
                                icon: icons
                                    ? Icons.align_horizontal_left
                                    : null,
                                label: labels ? '对齐' : null,
                                tooltip: '对齐所选卡片',
                                touchTarget: touch,
                                compact: true,
                                onTap: layout.ready
                                    ? () => _align(button)
                                    : null,
                              ),
                            ),
                            LinearSurfaceButton(
                              key: const ValueKey('tools-parent'),
                              icon: icons ? Icons.link : null,
                              label: labels ? '上级' : null,
                              tooltip: '搜索并更换上级',
                              touchTarget: touch,
                              compact: true,
                              onTap:
                                  layout.ready &&
                                      !c.editor.layoutOnly &&
                                      (!c.editor.multi || c.editor.count > 0)
                                  ? _parent
                                  : null,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
