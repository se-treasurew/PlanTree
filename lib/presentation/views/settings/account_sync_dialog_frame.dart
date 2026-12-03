import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import 'account_sync_button.dart';

class AccountSyncDialogFrame extends StatelessWidget {
  const AccountSyncDialogFrame({
    super.key,
    required this.title,
    required this.children,
    required this.actions,
    this.onClose,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Dialog(
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      insetPadding: EdgeInsets.all(tokens.space4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.space4,
                  vertical: tokens.space3,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (onClose != null)
                      AccountSyncButton(
                        key: const ValueKey<String>(
                          'account_sync_dialog_close',
                        ),
                        icon: Icons.close,
                        compact: true,
                        tooltip: '关闭',
                        onTap: onClose,
                      ),
                  ],
                ),
              ),
              Divider(
                height: tokens.borderWidth,
                thickness: tokens.borderWidth,
                color: tokens.borderSubtle,
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(tokens.space4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: tokens.space4,
                    children: children,
                  ),
                ),
              ),
              if (actions.isNotEmpty) ...<Widget>[
                Divider(
                  height: tokens.borderWidth,
                  thickness: tokens.borderWidth,
                  color: tokens.borderSubtle,
                ),
                Container(
                  color: tokens.bgCanvas,
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space4,
                    vertical: tokens.space3,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: tokens.space2,
                    runSpacing: tokens.space2,
                    children: actions,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
