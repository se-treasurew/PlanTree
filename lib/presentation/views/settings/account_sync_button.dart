import 'package:material_ui/material_ui.dart';

import '../../widgets/linear_surface_button.dart';

class AccountSyncButton extends StatelessWidget {
  const AccountSyncButton({
    super.key,
    required this.onTap,
    this.label,
    this.icon,
    this.tooltip,
    this.isPrimary = false,
    this.isDanger = false,
    this.compact = false,
  });

  final VoidCallback? onTap;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool isPrimary;
  final bool isDanger;
  final bool compact;

  @override
  Widget build(BuildContext context) => LinearSurfaceButton(
    onTap: onTap,
    label: label,
    icon: icon,
    tooltip: tooltip,
    isPrimary: isPrimary,
    isDanger: isDanger,
    compact: compact,
    touchTarget: Theme.of(context).platform == TargetPlatform.android,
  );
}
