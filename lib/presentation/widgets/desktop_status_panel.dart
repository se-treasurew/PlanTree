import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../core/theme/app_tokens.dart';

/// Displays current Windows tray & startup lifecycle status with Linear flat
/// controls for Slice 1 verification.
class DesktopStatusPanel extends StatelessWidget {
  const DesktopStatusPanel({super.key, required this.lifecycle});

  final DesktopLifecycleService lifecycle;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.all(tokens.space4),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('桌面生命周期状态', style: textTheme.titleSmall),
          SizedBox(height: tokens.space3),
          _StatusRow(
            label: '系统托盘',
            value: lifecycle.isTrayActive ? '已就绪（关闭窗口将隐藏至托盘）' : '未启用（正常关闭退出）',
            accentColor: lifecycle.isTrayActive
                ? tokens.semanticDone
                : tokens.textSecondary,
          ),
          SizedBox(height: tokens.space2),
          _StatusRow(
            label: '启动模式',
            value: lifecycle.launchedMinimized ? '静默自启（--minimized）' : '常规前台启动',
            accentColor: tokens.textPrimary,
          ),
          if (lifecycle.isDesktopSupported) ...<Widget>[
            SizedBox(height: tokens.space4),
            Wrap(
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              children: <Widget>[
                if (lifecycle.isTrayActive)
                  _FlatActionButton(
                    label: '隐藏至托盘',
                    onTap: () => unawaited(lifecycle.hideToTray()),
                  ),
                _FlatActionButton(
                  label: '安全退出',
                  isDanger: true,
                  onTap: () => unawaited(lifecycle.exitApplication()),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(label, style: textTheme.bodySmall),
        ),
        SizedBox(width: tokens.space2),
        Expanded(
          child: Text(
            value,
            style: textTheme.bodyMedium?.copyWith(color: accentColor),
          ),
        ),
      ],
    );
  }
}

class _FlatActionButton extends StatefulWidget {
  const _FlatActionButton({
    required this.label,
    required this.onTap,
    this.isDanger = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isDanger;

  @override
  State<_FlatActionButton> createState() => _FlatActionButtonState();
}

class _FlatActionButtonState extends State<_FlatActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color bg = _hovered
        ? (widget.isDanger ? tokens.semanticOverdueBg : tokens.bgHover)
        : tokens.bgSurface;
    final Color fg =
        widget.isDanger ? tokens.semanticOverdue : tokens.textPrimary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: Text(
            widget.label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
