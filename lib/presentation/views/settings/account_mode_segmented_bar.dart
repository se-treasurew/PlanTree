import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

/// Full-width Linear-style 2-way segmented bar for switching between sign-in
/// and registration without hiding either mode behind a manual server check.
class AccountModeSegmentedBar extends StatelessWidget {
  const AccountModeSegmentedBar({
    super.key,
    required this.register,
    required this.enabled,
    required this.onChanged,
  });

  final bool register;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      key: const ValueKey<String>('account_mode_segmented_bar'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _SegmentTab(
              key: const ValueKey<String>('account_mode_login'),
              label: '登录账号',
              selected: !register,
              enabled: enabled,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: _SegmentTab(
              key: const ValueKey<String>('account_mode_register'),
              label: '注册账号',
              selected: register,
              enabled: enabled,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentTab extends StatefulWidget {
  const _SegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_SegmentTab> createState() => _SegmentTabState();
}

class _SegmentTabState extends State<_SegmentTab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool canTap = widget.enabled && !widget.selected;
    final Color bg = widget.selected
        ? tokens.bgSurface
        : (_hovered && canTap ? tokens.bgHover : tokens.bgCanvas);
    final Color border = widget.selected ? tokens.borderStrong : bg;
    final Color fg = !widget.enabled
        ? tokens.textMuted
        : (widget.selected ? tokens.textPrimary : tokens.textSecondary);
    return MouseRegion(
      cursor: canTap ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          constraints: Theme.of(context).platform == TargetPlatform.android
              ? BoxConstraints(minHeight: tokens.touchTargetMin)
              : null,
          duration: tokens.hoverDuration,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            border: Border.all(color: border, width: tokens.borderWidth),
          ),
          child: Text(
            widget.label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: fg,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact opt-in checkbox for storing the login password in the OS secure vault.
class AccountRememberPasswordRow extends StatelessWidget {
  const AccountRememberPasswordRow({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged(!value) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: Theme.of(context).platform == TargetPlatform.android
                ? tokens.touchTargetMin
                : 0,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  key: const ValueKey<String>('account_sync_remember_password'),
                  value: value,
                  onChanged: enabled
                      ? (bool? next) => onChanged(next ?? false)
                      : null,
                ),
              ),
              SizedBox(width: tokens.space2),
              Flexible(
                child: Text(
                  '记住密码（系统加密保存）',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: enabled ? tokens.textSecondary : tokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
