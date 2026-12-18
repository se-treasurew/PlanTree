import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/canvas_layer.dart';
import '../../../domain/models/planning_snapshot.dart';
import 'preview_controller.dart';
import 'preview_label.dart';
import 'time_lane_card.dart';
import 'workspace_commands.dart';
import 'workspace_gestures.dart';
import 'workspace_overview.dart';
import 'workspace_title.dart';

part 'preview_card_content.dart';
part 'preview_list.dart';

/// Calendar visibility is a per-workspace preference, never a filter on the tree.
class PlanningCalendarViews extends InheritedWidget {
  const PlanningCalendarViews({
    super.key,
    required this.settings,
    required super.child,
  });
  final AppSettings settings;

  static AppSettings of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PlanningCalendarViews>()
          ?.settings ??
      AppSettings.defaults;

  @override
  bool updateShouldNotify(PlanningCalendarViews oldWidget) =>
      oldWidget.settings != settings;
}

class PreviewNode extends StatelessWidget {
  const PreviewNode({
    super.key,
    required this.node,
    required this.controller,
    required this.onOpen,
    this.row = false,
    this.tallLane = false,
    this.level = CanvasDetail.standard,
    this.overviewPick,
  });
  final TreeDisplayNode node;
  final PreviewController controller;
  final VoidCallback onOpen;
  final bool row;
  final bool tallLane;
  final CanvasDetail level;
  final GestureTapUpCallback? overviewPick;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final active = controller;
    final layers = !row && active is WorkspaceTreeController
        ? active.layers
        : null;
    final contextOnly = layers?.contextOnly(node) == true;
    final info = PreviewLabel.forNode(
      node,
      controller.data.today,
      t,
      colors: layers?.shows(CanvasLayer.colors) ?? true,
    );
    final editor = active is WorkspaceTreeController ? active.editor : null;
    final selected =
        editor?.selected(node) ?? (controller.selected?.nodeId == node.nodeId);
    if (active is WorkspaceTreeController &&
        active.editor.editing?.nodeId == node.nodeId) {
      return WorkspaceTitle(
        controller: active,
        title: active.editor.editing!.title,
      );
    }
    final picking = editor != null && editor.multi && editor.accepts(node);
    final task = controller.data.tasks[node.taskId];
    final hidden =
        task != null &&
        !PlanningCalendarViews.of(context)
            .isGranularityVisible(task.granularity);
    final lane = !row && active is WorkspaceTreeController && active.timeLanes;
    final inPath =
        lane &&
        !active.layout.active &&
        !active.editor.multi &&
        active.layers.shows(CanvasLayer.links) &&
        active.projection
            .ancestors(active.selected?.nodeId)
            .contains(node.nodeId);
    final caption = [
      if (contextOnly) lane ? '上级' : '上级路径',
      if (hidden) '视图已隐藏',
      if (layers?.crossPeriod(node) == true) '跨期',
      if (lane && !active.layout.active)
        timeLaneCaption(node, active)
      else
        info.caption,
    ].join(' · ');
    final timeNode = active is WorkspaceTreeController && active.byTime;
    final canMove =
        timeNode &&
        !active.tasksOnly &&
        !contextOnly &&
        node.task?.isTodo == true &&
        !active.layout.active;
    final historical = node.record != null;
    final container =
        node.kind == DisplayKind.period ||
        node.kind == DisplayKind.independent ||
        node.kind == DisplayKind.archive;
    final folded = controller.folded.contains(node.nodeId);
    final background = selected
        ? t.bgSelected
        : historical || container || contextOnly
        ? t.bgCanvas
        : t.bgSurface;
    final heading = node.kind == DisplayKind.goal;
    final fold = node.children.isEmpty || level == CanvasDetail.overview
        ? null
        : IconButton(
            key: ValueKey('fold-${node.nodeId}'),
            tooltip: folded ? '展开分支' : '折叠分支',
            iconSize: 18,
            padding: EdgeInsets.zero,
            color: t.textSecondary,
            onPressed: () {
              if (editor?.suppressCardTap == true) return;
              controller.toggleFold(node);
            },
            icon: Icon(folded ? Icons.chevron_right : Icons.expand_more),
          );
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: lane && (contextOnly || historical) && !selected
            ? null
            : row && !selected
            ? Border(
                bottom: BorderSide(color: t.borderSubtle, width: t.borderWidth),
              )
            : Border.all(
                color: selected
                    ? t.accentPrimary
                    : heading || inPath
                    ? t.accentPrimary.withValues(alpha: .55)
                    : t.borderStrong,
                width: t.borderWidth,
              ),
        borderRadius: row && !selected
            ? null
            : BorderRadius.circular(t.radiusMd),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: ValueKey('open-${node.nodeId}'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: overviewPick,
                  onTap: overviewPick != null
                      ? null
                      : active is WorkspaceTreeController
                      ? () => openWorkspaceNode(context, active, node, onOpen)
                      : onOpen,
                  child: _CardContent(
                    node: node,
                    tallLane: tallLane,
                    selected: selected,
                    picking: picking,
                    hidden: hidden || contextOnly,
                    label: info,
                    caption: caption,
                    level: level,
                    layers: layers,
                    marker: !picking && timeNode && (historical || canMove)
                        ? _TimeMarker(readOnly: historical)
                        : null,
                  ),
                ),
              ),
            ),
          ),
          if (level == CanvasDetail.close &&
              !picking &&
              active is WorkspaceTreeController &&
              !editor!.multi &&
              (node.task != null || node.goal != null))
            SizedBox(
              width: 36,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (fold != null) Expanded(child: fold),
                  Expanded(
                    child: Tooltip(
                      message: '卡片操作',
                      child: GestureDetector(
                        key: ValueKey('quick-${node.nodeId}'),
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          if (editor.suppressCardTap) return;
                          nodeMenu(
                            context,
                            active,
                            node,
                            d.globalPosition,
                            onOpen,
                          );
                        },
                        child: const Icon(Icons.more_horiz, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ?fold,
        ],
      ),
    );
    final framed = lane && !selected && (contextOnly || historical)
        ? CustomPaint(
            foregroundPainter: TimeLaneOutline(t, historical, inPath),
            child: card,
          )
        : card;
    return active is WorkspaceTreeController
        ? WorkspaceGestures(
            controller: active,
            node: node,
            onOpen: onOpen,
            child: framed,
          )
        : card;
  }
}
