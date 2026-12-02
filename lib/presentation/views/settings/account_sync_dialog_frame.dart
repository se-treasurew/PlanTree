import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

class AccountSyncDialogFrame extends StatelessWidget {
  const AccountSyncDialogFrame({
    super.key,
    required this.title,
    required this.children,
    required this.actions,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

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
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: tokens.space3,
            children: <Widget>[
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              ...children,
              if (actions.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: tokens.space2,
                  runSpacing: tokens.space2,
                  children: actions,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
