import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Crisp Linear-style mobile exit confirmation dialog replacing the raw
/// Material [AlertDialog] on Android back navigation.
Future<bool> showMobileExitDialog(BuildContext context) async {
  final bool? exit = await showDialog<bool>(
    context: context,
    builder: (BuildContext _) => const _MobileExitDialog(),
  );
  return exit == true;
}

class _MobileExitDialog extends StatelessWidget {
  const _MobileExitDialog();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Dialog(
      key: const ValueKey<String>('mobile_exit_dialog'),
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.space4,
                  tokens.space4,
                  tokens.space4,
                  tokens.space3,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: tokens.bgSelected,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusMd,
                            ),
                          ),
                          child: Icon(
                            Icons.logout_rounded,
                            size: 16,
                            color: tokens.accentPrimary,
                          ),
                        ),
                        SizedBox(width: tokens.space2),
                        Expanded(
                          child: Text('退出 PlanTree？', style: textTheme.titleLarge),
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.space2),
                    Text(
                      '当前数据已保存在本地，退出后不会丢失任务与提醒设置。',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: tokens.borderWidth,
                thickness: tokens.borderWidth,
                color: tokens.borderSubtle,
              ),
              ColoredBox(
                color: tokens.bgCanvas,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space4,
                    vertical: tokens.space3,
                  ),
                  child: Row(
                    spacing: tokens.space2,
                    children: <Widget>[
                      Expanded(
                        child: _MobileDialogActionButton(
                          key: const ValueKey<String>('mobile_exit_cancel'),
                          label: '取消',
                          background: tokens.bgSurface,
                          borderColor: tokens.borderStrong,
                          foreground: tokens.textPrimary,
                          onTap: () => Navigator.of(context).pop(false),
                        ),
                      ),
                      Expanded(
                        child: _MobileDialogActionButton(
                          key: const ValueKey<String>('mobile_exit_confirm'),
                          label: '退出',
                          background: tokens.semanticOverdueBg,
                          borderColor: tokens.semanticOverdue.withValues(
                            alpha: 0.32,
                          ),
                          foreground: tokens.semanticOverdue,
                          fontWeight: FontWeight.w600,
                          onTap: () => Navigator.of(context).pop(true),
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
    );
  }
}

class _MobileDialogActionButton extends StatelessWidget {
  const _MobileDialogActionButton({
    super.key,
    required this.label,
    required this.background,
    required this.borderColor,
    required this.foreground,
    required this.onTap,
    this.fontWeight = FontWeight.w500,
  });

  final String label;
  final Color background;
  final Color borderColor;
  final Color foreground;
  final VoidCallback onTap;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: tokens.touchTargetMin),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(color: borderColor, width: tokens.borderWidth),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: foreground,
              fontWeight: fontWeight,
            ),
          ),
        ),
      ),
    );
  }
}
