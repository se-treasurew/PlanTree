import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

/// A node replaces its card in place while editing. The input owns text
/// navigation, clipboard, undo and IME composition until submitted or cancelled.
class WorkspaceTitle extends StatefulWidget {
  const WorkspaceTitle({
    super.key,
    required this.controller,
    required this.title,
  });
  final WorkspaceTreeController controller;
  final String title;
  @override
  State<WorkspaceTitle> createState() => _WorkspaceTitleState();
}

class _WorkspaceTitleState extends State<WorkspaceTitle> {
  late final _text = TextEditingController(text: widget.title)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.title.length,
    );
  final _focus = FocusNode();
  bool _saving = false;
  bool get _composing =>
      _text.value.composing.isValid && !_text.value.composing.isCollapsed;

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _composing) return;
    final c = widget.controller;
    if (_text.text.trim().isEmpty) {
      planningMessage(context, '请输入标题。');
      _focus.requestFocus();
      return;
    }
    _saving = true;
    try {
      await c.editor.saveTitle(_text.text);
      if (c.graph && c.editor.focus.context != null) {
        c.editor.focus.requestFocus();
      }
    } catch (error) {
      if (mounted) {
        planningMessage(context, planningError(error));
        _focus.requestFocus();
      }
    } finally {
      _saving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final editor = widget.controller.editor;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.bgSurface,
        border: Border.all(color: t.accentPrimary, width: t.borderWidth),
        borderRadius: BorderRadius.circular(t.radiusMd),
      ),
      child: Focus(
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              !_composing &&
              !_saving) {
            editor.cancelRename();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.space1),
          child: TextField(
            key: const ValueKey('workspace-inline-title'),
            focusNode: _focus,
            autofocus: true,
            controller: _text,
            textInputAction: TextInputAction.done,
            onTapOutside: (_) {
              if (!_saving) editor.cancelRename();
            },
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: t.space1,
                vertical: t.space2,
              ),
              suffixIconConstraints: const BoxConstraints.tightFor(
                width: 32,
                height: 32,
              ),
              suffixIcon: IconButton(
                tooltip: '保存标题',
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.check, size: 17),
                onPressed: _save,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
