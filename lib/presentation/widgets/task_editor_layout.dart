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
    final save = LinearSurfaceButton(
      key: const ValueKey<String>('editor_save_button'),
      label: submitLabel,
      isPrimary: true,
      touchTarget: fullScreen,
      onTap: saving ? null : onSubmit,
    );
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
        if (fullScreen) Expanded(child: save) else save,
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
    final header = DecoratedBox(
      key: const ValueKey('mobile_editor_heading'),
      decoration: BoxDecoration(border: Border(bottom: separator)),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回',
            style: IconButton.styleFrom(
              minimumSize: Size.square(tokens.touchTargetMin),
              visualDensity: VisualDensity.standard,
            ),
            onPressed: () => Navigator.of(context).pop(),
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
    );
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
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    // In landscape a raised keyboard may leave only enough
                    // room for a single field above the action bar.
                    final pinHeader =
                        bounds.maxHeight >= tokens.touchTargetMin * 5;
                    final inset = pinHeader ? tokens.space4 : tokens.space2;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (pinHeader) header,
                        Expanded(
                          key: const ValueKey('mobile_editor_body'),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!pinHeader) header,
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: tokens.space4,
                                    vertical: inset,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: fields,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            border: Border(top: separator),
                            color: tokens.bgCanvas,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.space4,
                            vertical: pinHeader ? tokens.space2 : tokens.space1,
                          ),
                          child: _actions(context),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
