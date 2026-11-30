import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../widgets/linear_surface_button.dart';

/// Prompts the user to hide PlanTree to the system tray or exit completely,
/// with an optional "后续不再询问" persistence toggle configurable in Settings.
Future<WindowCloseBehavior?> showWindowCloseDialog(
  BuildContext context, {
  required bool trayAvailable,
  required Future<void> Function(WindowCloseBehavior) onRemember,
}) {
  return showDialog<WindowCloseBehavior>(
    context: context,
    builder: (_) => _CloseWindowDialog(
      trayAvailable: trayAvailable,
      onRemember: onRemember,
    ),
  );
}

class _CloseWindowDialog extends StatefulWidget {
  const _CloseWindowDialog({
    required this.trayAvailable,
    required this.onRemember,
  });

  final bool trayAvailable;
  final Future<void> Function(WindowCloseBehavior) onRemember;

  @override
  State<_CloseWindowDialog> createState() => _CloseWindowDialogState();
}

class _CloseWindowDialogState extends State<_CloseWindowDialog> {
  bool _remember = false;
  bool _saving = false;
  bool _saveFailed = false;

  void _setRemember(bool value) {
    if (_saving) return;
    setState(() {
      _remember = value;
      _saveFailed = false;
    });
  }

  Future<void> _choose(WindowCloseBehavior choice) async {
    if (_saving) return;
    if (_remember) {
      setState(() {
        _saving = true;
        _saveFailed = false;
      });
      try {
        await widget.onRemember(choice);
      } catch (_) {
        if (mounted) {
          setState(() {
            _saving = false;
            _saveFailed = true;
          });
        }
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(choice);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return PopScope<WindowCloseBehavior>(
      canPop: !_saving,
      child: Dialog(
        key: const ValueKey<String>('window_close_dialog'),
        backgroundColor: tokens.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 432),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(tokens.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: tokens.bgSelected,
                        borderRadius: BorderRadius.circular(tokens.radiusMd),
                      ),
                      child: Icon(
                        Icons.desktop_windows_outlined,
                        size: 16,
                        color: tokens.accentPrimary,
                      ),
                    ),
                    SizedBox(width: tokens.space2),
                    Expanded(child: Text('关闭 PlanTree', style: textTheme.titleLarge)),
                    LinearSurfaceButton(
                      icon: Icons.close,
                      compact: true,
                      tooltip: '取消 (Esc)',
                      onTap: _saving ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                SizedBox(height: tokens.space3),
                Text(
                  widget.trayAvailable
                      ? '最小化到托盘后，PlanTree 将在后台静默运行并持续守护任务提醒。'
                      : '系统托盘不可用。你可以退出应用或保留当前窗口。',
                  style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
                ),
                SizedBox(height: tokens.space3),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space3,
                    vertical: tokens.space2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.bgCanvas,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: tokens.borderSubtle,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Checkbox(
                            key: const ValueKey<String>('window_close_remember'),
                            value: _remember,
                            onChanged: _saving
                                ? null
                                : (bool? v) => _setRemember(v ?? false),
                            activeColor: tokens.accentPrimary,
                            checkColor: tokens.bgSurface,
                            side: BorderSide(
                              color: tokens.borderStrong,
                              width: tokens.borderWidth,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(tokens.radiusSm),
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        SizedBox(width: tokens.space2),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: _saving ? null : () => _setRemember(!_remember),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '后续不再询问',
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '保存本次选择，后续可随时在「设置 → 桌面与后台」修改',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_saveFailed || _saving) ...<Widget>[
                  SizedBox(height: tokens.space2),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _saveFailed
                          ? '未能保存关闭设置，请重试或取消勾选后仅执行本次操作。'
                          : '正在保存…',
                      style: textTheme.bodySmall?.copyWith(
                        color: _saveFailed
                            ? tokens.semanticOverdue
                            : tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
                SizedBox(height: tokens.space4),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: tokens.space2,
                  runSpacing: tokens.space2,
                  children: <Widget>[
                    LinearSurfaceButton(
                      key: const ValueKey<String>('window_close_cancel'),
                      label: '取消',
                      onTap: _saving ? null : () => Navigator.of(context).pop(),
                    ),
                    LinearSurfaceButton(
                      key: const ValueKey<String>('window_close_exit'),
                      label: '退出 PlanTree',
                      isDanger: true,
                      onTap: _saving
                          ? null
                          : () => _choose(WindowCloseBehavior.exit),
                    ),
                    if (widget.trayAvailable)
                      LinearSurfaceButton(
                        key: const ValueKey<String>('window_close_hide'),
                        label: '最小化到托盘',
                        isPrimary: true,
                        onTap: _saving
                            ? null
                            : () => _choose(WindowCloseBehavior.hideToTray),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
