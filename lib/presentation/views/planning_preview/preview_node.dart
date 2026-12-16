import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/planning_snapshot.dart';
import 'preview_controller.dart';
import 'preview_label.dart';
import 'workspace_gestures.dart';
import 'workspace_title.dart';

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
  });
  final TreeDisplayNode node;
  final PreviewController controller;
  final VoidCallback onOpen;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final info = PreviewLabel.forNode(node, controller.data.today, t);
    final active = controller;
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
    final caption = hidden ? '视图已隐藏 · ${info.caption}' : info.caption;
    final timeNode = active is WorkspaceTreeController && active.byTime;
    final canMove =
        timeNode && node.task?.isTodo == true && !active.layout.active;
    final historical = node.record != null;
    final container =
        node.kind == DisplayKind.period ||
        node.kind == DisplayKind.independent ||
        node.kind == DisplayKind.archive;
    final folded = controller.folded.contains(node.nodeId);
    final background = selected
        ? t.bgSelected
        : historical || container
        ? t.bgCanvas
        : t.bgSurface;
    final heading = node.kind == DisplayKind.goal;
    final style = Theme.of(context).textTheme.bodySmall!;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: row && !selected
            ? Border(
                bottom: BorderSide(color: t.borderSubtle, width: t.borderWidth),
              )
            : Border.all(
                color: selected
                    ? t.accentPrimary
                    : heading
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
                  onTap: active is WorkspaceTreeController
                      ? () => openWorkspaceNode(context, active, node, onOpen)
                      : onOpen,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: t.space3,
                      right: node.children.isEmpty ? t.space2 : 0,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          picking
                              ? (selected
                                    ? Icons.check_box
                                    : Icons.check_box_outline_blank)
                              : info.icon,
                          size: 17,
                          color: hidden ? t.textMuted : info.color,
                        ),
                        SizedBox(width: t.space2),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      node.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.tabular(
                                        style.copyWith(
                                          fontSize: 14,
                                          color: selected
                                              ? t.accentPrimary
                                              : historical || hidden
                                              ? t.textSecondary
                                              : t.textPrimary,
                                          fontWeight: heading || selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!picking &&
                                      timeNode &&
                                      (historical || canMove))
                                    _TimeMarker(readOnly: historical),
                                ],
                              ),
                              SizedBox(height: t.space1),
                              Text(
                                caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabular(
                                  style.copyWith(
                                    fontSize: 11,
                                    color: hidden
                                        ? t.textSecondary
                                        : info.color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (node.children.isNotEmpty)
            IconButton(
              key: ValueKey('fold-${node.nodeId}'),
              tooltip: folded ? '展开分支' : '折叠分支',
              iconSize: 18,
              color: t.textSecondary,
              onPressed: () {
                if (editor?.suppressCardTap == true) return;
                controller.toggleFold(node);
              },
              icon: Icon(folded ? Icons.chevron_right : Icons.expand_more),
            ),
        ],
      ),
    );
    return active is WorkspaceTreeController
        ? WorkspaceGestures(
            controller: active,
            node: node,
            onOpen: onOpen,
            child: card,
          )
        : card;
  }
}

class _TimeMarker extends StatelessWidget {
  const _TimeMarker({required this.readOnly});
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final hint = readOnly
        ? '历史安排只读，打开详情可定位当前安排'
        : mobile
        ? '长按拖动到顶部改期栏或其他周期'
        : '按住左键拖到顶部改期栏或其他周期';
    final marker = readOnly
        ? Text(
            '只读',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontSize: 11, color: t.textSecondary),
          )
        : MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Icon(Icons.drag_indicator, size: 16, color: t.textSecondary),
          );
    return Padding(
      padding: EdgeInsets.only(left: t.space1),
      // Mobile long-press belongs to the task, never to a tooltip.
      child: mobile
          ? Semantics(hint: hint, child: marker)
          : Tooltip(message: hint, child: marker),
    );
  }
}
