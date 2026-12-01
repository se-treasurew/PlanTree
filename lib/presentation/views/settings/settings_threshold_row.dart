import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../widgets/linear_surface_button.dart';
import 'settings_section_card.dart';

/// Linear Crisp Light `0–100%` slider + stepper settings row for configuring
/// the timeline zoom threshold below which direct block dragging is locked.
class SettingsThresholdRow extends StatefulWidget {
  const SettingsThresholdRow({
    super.key,
    required this.valuePercent,
    required this.disabled,
    required this.onCommitted,
  });

  final int valuePercent;
  final bool disabled;
  final ValueChanged<int> onCommitted;

  @override
  State<SettingsThresholdRow> createState() => _SettingsThresholdRowState();
}

class _SettingsThresholdRowState extends State<SettingsThresholdRow> {
  int? _draftPercent;

  int get _effectivePercent => (_draftPercent ?? widget.valuePercent).clamp(
        AppSettings.minTimelineDragLockThresholdPercent,
        AppSettings.maxTimelineDragLockThresholdPercent,
      );

  @override
  void didUpdateWidget(covariant SettingsThresholdRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.valuePercent != widget.valuePercent) {
      _draftPercent = null;
    }
  }

  void _stepBy(int delta) {
    if (widget.disabled) {
      return;
    }
    final int next = (_effectivePercent + delta).clamp(
      AppSettings.minTimelineDragLockThresholdPercent,
      AppSettings.maxTimelineDragLockThresholdPercent,
    );
    if (next == widget.valuePercent && _draftPercent == null) {
      return;
    }
    setState(() => _draftPercent = null);
    widget.onCommitted(next);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final int current = _effectivePercent;
    final bool disabled = widget.disabled;

    final String description = disabled
        ? '需先开启上方「时间轴滚轮缩放与右键拖拽」'
        : (current == 0
            ? '当前已关闭（所有缩放比例均允许拖动任务块）'
            : '缩放低于 $current% 时锁定任务块拖动与边缘缩放（设为 0% 关闭）');

    return SettingsActionRow(
      label: '低缩放防误拖阈值',
      description: description,
      mutedLabel: disabled,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LinearSurfaceButton(
            key: const ValueKey<String>('setting_threshold_dec'),
            icon: Icons.remove_rounded,
            compact: true,
            tooltip: '降低 5%',
            onTap: (disabled || current <= 0) ? null : () => _stepBy(-5),
          ),
          SizedBox(width: tokens.space1),
          SizedBox(
            width: 132,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor:
                    disabled ? tokens.borderStrong : tokens.accentPrimary,
                inactiveTrackColor: tokens.borderSubtle,
                thumbColor:
                    disabled ? tokens.textMuted : tokens.accentPrimary,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 6,
                  elevation: 0,
                  pressedElevation: 0,
                ),
                tickMarkShape: SliderTickMarkShape.noTickMark,
              ),
              child: Slider(
                key: const ValueKey<String>('setting_threshold_slider'),
                value: current.toDouble(),
                min: AppSettings.minTimelineDragLockThresholdPercent.toDouble(),
                max: AppSettings.maxTimelineDragLockThresholdPercent.toDouble(),
                divisions: AppSettings.maxTimelineDragLockThresholdPercent,
                onChanged: disabled
                    ? null
                    : (double v) => setState(() => _draftPercent = v.round()),
                onChangeEnd: disabled
                    ? null
                    : (double v) {
                        final int committed = v.round();
                        setState(() => _draftPercent = null);
                        if (committed != widget.valuePercent) {
                          widget.onCommitted(committed);
                        }
                      },
              ),
            ),
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('setting_threshold_inc'),
            icon: Icons.add_rounded,
            compact: true,
            tooltip: '提高 5%',
            onTap: (disabled || current >= 100) ? null : () => _stepBy(5),
          ),
          SizedBox(width: tokens.space2),
          Container(
            key: const ValueKey<String>('setting_threshold_value'),
            width: 46,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (!disabled && current > 0)
                  ? tokens.bgSelected
                  : tokens.bgCanvas,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              '$current%',
              style: AppTheme.tabular(
                textTheme.labelSmall!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: (!disabled && current > 0)
                      ? tokens.accentPrimary
                      : tokens.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
