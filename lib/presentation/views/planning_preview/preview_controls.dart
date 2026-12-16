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
    required this.portrait,
  });
  final PreviewController controller;
  final ValueChanged<double> zoom;
  final VoidCallback fit;
  final VoidCallback focus;
  final bool touch;
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = controller;
    final canFocus = c is WorkspaceTreeController && c.editor.multi
        ? c.editor.count > 0
        : c.selected != null;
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
            _control(
              Icons.rotate_90_degrees_cw_outlined,
              '切换横纵布局',
              () => controller.toggleOrientation(portrait: portrait),
            ),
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
