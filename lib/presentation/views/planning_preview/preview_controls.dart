import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'preview_controller.dart';

class PreviewMonth extends StatelessWidget {
  const PreviewMonth({super.key, required this.controller});
  final PreviewController controller;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    void page(int delta) =>
        c.goToMonth(DateTime(c.month.year, c.month.month + delta));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: '上个月',
          onPressed: c.canStepBack ? () => page(-1) : null,
          icon: const Icon(Icons.chevron_left, size: 18),
        ),
        TextButton(
          onPressed: () async {
            final key = await showTargetPeriodPickerDialog(
              context,
              granularity: Granularity.month,
              initialPeriodKey: c.monthKey,
              today: c.data.today,
              title: '选择时间树月份',
            );
            if (key == null || !context.mounted) return;
            c.goToMonth(Granularity.month.tryParsePeriodRange(key)!.start);
          },
          child: Text(
            c.monthKey,
            style: AppTheme.tabular(Theme.of(context).textTheme.titleSmall!),
          ),
        ),
        IconButton(
          tooltip: '下个月',
          onPressed: c.canStepForward ? () => page(1) : null,
          icon: const Icon(Icons.chevron_right, size: 18),
        ),
      ],
    );
  }
}

class CanvasControls extends StatelessWidget {
  const CanvasControls({
    super.key,
    required this.controller,
    required this.zoom,
    required this.fit,
    required this.focus,
    required this.touch,
    required this.portraitWidth,
  });
  final PreviewController controller;
  final ValueChanged<double> zoom;
  final VoidCallback fit;
  final VoidCallback focus;
  final bool touch;
  final double? portraitWidth;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = controller;
    final canFocus = c is WorkspaceTreeController && c.editor.multi
        ? c.editor.count > 0
        : c.selected != null;
    final layout = c is WorkspaceTreeController ? c.layout : null;
    if (layout != null && layout.error != null) {
      return Center(
        child: LinearSurfaceButton(
          key: const ValueKey('layout-retry'),
          icon: Icons.refresh,
          label: '${layout.error} · 重新载入',
          touchTarget: touch,
          onTap: layout.retry,
        ),
      );
    }
    final free = layout?.active == true;
    final narrow =
        touch &&
        (MediaQuery.sizeOf(context).width < 384 ||
            MediaQuery.textScalerOf(context).scale(12) > 16);
    Widget mode(bool manual) {
      final label = manual ? '自由布局' : '自动布局';
      final selected = free == manual;
      return Semantics(
        selected: selected,
        child: LinearSurfaceButton(
          key: ValueKey(manual ? 'layout-free' : 'layout-auto'),
          label: touch ? label.substring(0, 2) : label,
          tooltip: narrow ? '切换到$label' : label,
          icon: touch
              ? null
              : manual
              ? Icons.open_with
              : Icons.auto_awesome_motion_outlined,
          compact: true,
          isActive: selected,
          touchTarget: touch,
          onTap: layout!.ready
              ? () => layout.setFree(
                  manual,
                  compactWidth: c.compactPhone ? portraitWidth : null,
                )
              : null,
        ),
      );
    }

    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _control(Icons.remove, '缩小', () => zoom(1 / 1.25)),
            SizedBox(width: t.space1),
            _control(Icons.add, '放大', () => zoom(1.25)),
            SizedBox(width: t.space1),
            _control(Icons.fit_screen_outlined, '适合屏幕', fit),
            SizedBox(width: t.space1),
            _control(
              Icons.center_focus_strong,
              '定位选中节点',
              canFocus ? focus : null,
            ),
            SizedBox(width: t.space1),
            if (!free)
              _control(
                Icons.rotate_90_degrees_cw_outlined,
                '切换横纵布局',
                () => controller.toggleOrientation(
                  portrait: portraitWidth != null,
                ),
              )
            else
              CanvasLockButton(layout: layout!, touch: touch),
            if (layout != null) ...[
              SizedBox(width: t.space2),
              if (narrow)
                mode(!free)
              else ...[
                mode(false),
                SizedBox(width: t.space1),
                mode(true),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _control(IconData icon, String label, VoidCallback? onTap) =>
      LinearSurfaceButton(
        icon: icon,
        tooltip: label,
        onTap: onTap,
        touchTarget: touch,
        compact: true,
      );
}

class CanvasLockButton extends StatelessWidget {
  const CanvasLockButton({
    super.key,
    required this.layout,
    required this.touch,
    this.onClose,
  });
  final WorkspaceLayout layout;
  final bool touch;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final ids = layout.selection;
    final unlock = ids.isNotEmpty && ids.every(layout.locked);
    final label = unlock ? '解锁位置' : '锁定位置';
    return LinearSurfaceButton(
      key: ValueKey(onClose == null ? 'layout-lock' : 'inspector-lock'),
      icon: unlock ? Icons.lock_open : Icons.lock_outline,
      tooltip: label,
      label: touch && onClose == null ? null : label,
      compact: onClose == null,
      touchTarget: touch,
      onTap: !layout.ready || ids.isEmpty
          ? null
          : () async {
              onClose?.call();
              await layout.setLocked(ids, !unlock);
            },
    );
  }
}
