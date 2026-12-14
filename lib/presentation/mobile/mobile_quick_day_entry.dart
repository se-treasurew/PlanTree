import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../providers/day_view_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_action_dialogs.dart';

class MobileQuickDayEntry extends ConsumerStatefulWidget {
  const MobileQuickDayEntry({
    super.key,
    required this.date,
    required this.focusNode,
    this.compact = false,
  });

  final DateTime date;
  final FocusNode focusNode;
  final bool compact;

  @override
  ConsumerState<MobileQuickDayEntry> createState() =>
      _MobileQuickDayEntryState();
}

class _MobileQuickDayEntryState extends ConsumerState<MobileQuickDayEntry> {
  final TextEditingController _title = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final String draft = _title.text;
    final String title = draft.trim();
    if (title.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(taskActionsProvider)
          .quickCreateDayTask(title, widget.date);
      if (mounted && _title.text == draft) _title.clear();
    } on Object catch (error) {
      if (mounted) {
        showTaskActionFeedback(
          context,
          describeActionError(error),
          isError: true,
          touchTarget: true,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          top: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: widget.compact ? tokens.space1 : tokens.space2,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: const ValueKey<String>('mobile_day_quick_title'),
                controller: _title,
                focusNode: widget.focusNode,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: '快速添加日任务',
                  constraints: BoxConstraints(minHeight: tokens.touchTargetMin),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: tokens.space3,
                    vertical: widget.compact ? tokens.space1 : tokens.space3,
                  ),
                ),
                onTapOutside: (_) => widget.focusNode.unfocus(),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => unawaited(_submit()),
              ),
            ),
            SizedBox(width: tokens.space2),
            TextFieldTapRegion(
              child: LinearSurfaceButton(
                key: const ValueKey<String>('mobile_day_quick_submit'),
                label: '添加',
                touchTarget: true,
                onTap: _saving || _title.text.trim().isEmpty
                    ? null
                    : () => unawaited(_submit()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
