import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

class TaskEditorTextFields extends StatelessWidget {
  const TaskEditorTextFields({
    super.key,
    required this.touchTarget,
    required this.titleController,
    required this.noteController,
    required this.titleFocus,
    required this.autofocus,
    required this.titleError,
    required this.titleAction,
    required this.onTitleChanged,
    required this.onTitleSubmitted,
  });

  final TextEditingController titleController;
  final TextEditingController noteController;
  final FocusNode titleFocus;
  final bool autofocus, touchTarget;
  final String? titleError;
  final TextInputAction? titleAction;
  final ValueChanged<String> onTitleChanged;
  final ValueChanged<String>? onTitleSubmitted;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final constraints = touchTarget
        ? BoxConstraints(minHeight: tokens.touchTargetMin)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const ValueKey<String>('editor_title_input'),
          controller: titleController,
          focusNode: titleFocus,
          autofocus: autofocus,
          textInputAction: titleAction,
          style: textTheme.bodyMedium,
          decoration: InputDecoration(
            constraints: constraints,
            labelText: touchTarget ? '任务标题' : null,
            hintText: '任务标题（必填）',
            errorText: titleError,
          ),
          onChanged: onTitleChanged,
          onSubmitted: onTitleSubmitted,
        ),
        SizedBox(height: tokens.space3),
        TextField(
          key: const ValueKey<String>('editor_note_input'),
          controller: noteController,
          maxLines: 3,
          minLines: 2,
          style: textTheme.bodySmall?.copyWith(color: tokens.textPrimary),
          decoration: InputDecoration(
            labelText: touchTarget ? '备注' : null,
            hintText: '备注（可选）',
          ),
        ),
      ],
    );
  }
}
