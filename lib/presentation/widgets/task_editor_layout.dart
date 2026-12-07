import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import 'linear_surface_button.dart';

/// Puts the same task fields in a desktop dialog or a mobile editing route.
class TaskEditorLayout extends StatelessWidget {
  const TaskEditorLayout({
    super.key,
    required this.fullScreen,
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.onSubmit,
    required this.formKey,
    required this.saving,
  });

  final bool fullScreen;
  final String title;
  final String submitLabel;
  final List<Widget> fields;
  final VoidCallback onSubmit;
  final GlobalKey<FormState> formKey;
  final bool saving;

  Widget _actions(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: <Widget>[
        LinearSurfaceButton(
          key: const ValueKey<String>('editor_cancel_button'),
          label: '取消',
          touchTarget: fullScreen,
          onTap: saving ? null : () => Navigator.of(context).pop(),
        ),
        SizedBox(width: tokens.space2),
        LinearSurfaceButton(
          key: const ValueKey<String>('editor_save_button'),
          label: submitLabel,
          isPrimary: true,
          touchTarget: fullScreen,
          onTap: saving ? null : onSubmit,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !saving,
    child: AbsorbPointer(
      absorbing: saving,
      child: Form(
        key: formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: _buildContent(context),
      ),
    ),
  );

  Widget _buildContent(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle? titleStyle = Theme.of(context).textTheme.titleLarge;
    if (!fullScreen) {
      return Dialog(
        backgroundColor: tokens.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(tokens.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(title, style: titleStyle),
                SizedBox(height: tokens.space3),
                ...fields,
                SizedBox(height: tokens.space4),
                _actions(context),
              ],
            ),
          ),
        ),
      );
    }

    final BorderSide separator = BorderSide(
      color: tokens.borderSubtle,
      width: tokens.borderWidth,
    );
    final bool keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    void dismissInput() => FocusManager.instance.primaryFocus?.unfocus();
    return PopScope<Object?>(
      canPop: !keyboardVisible,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && keyboardVisible) dismissInput();
      },
      child: Scaffold(
        key: const ValueKey<String>('mobile_task_editor'),
        backgroundColor: tokens.bgSurface,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: dismissInput,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border(bottom: separator),
                              ),
                              child: Row(
                                children: <Widget>[
                                  IconButton(
                                    tooltip: '返回',
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    icon: const Icon(Icons.arrow_back),
                                  ),
                                  Expanded(
                                    child: Semantics(
                                      header: true,
                                      child: Text(title, style: titleStyle),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(tokens.space3),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: fields,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(border: Border(top: separator)),
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space3,
                        vertical: tokens.space2,
                      ),
                      child: _actions(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
