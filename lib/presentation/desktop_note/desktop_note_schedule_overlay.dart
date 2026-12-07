import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../widgets/schedule_overlap_dialog.dart';

/// Displays the main engine's validated overlap without leaving the note.
class DesktopNoteScheduleOverlay extends StatelessWidget {
  const DesktopNoteScheduleOverlay({
    super.key,
    required this.overlap,
    required this.onDecision,
    required this.child,
  });

  final DesktopNoteScheduleOverlap? overlap;
  final ValueChanged<bool> onDecision;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final DesktopNoteScheduleOverlap? prompt = overlap;
    final AppTokens tokens = context.tokens;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ExcludeFocus(
          excluding: prompt != null,
          child: ExcludeSemantics(excluding: prompt != null, child: child),
        ),
        if (prompt != null) ...<Widget>[
          ModalBarrier(color: tokens.textPrimary.withValues(alpha: 0.35)),
          CallbackShortcuts(
            key: ValueKey<String>(prompt.confirmationId),
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  onDecision(false),
            },
            child: FocusScope(
              autofocus: true,
              child: ScheduleOverlapDialog(
                periodKey: prompt.periodKey,
                startMinute: prompt.startMinute,
                endMinute: prompt.endMinute,
                conflicts: <ScheduleOverlapEntry>[
                  for (final DesktopNoteTaskEntry conflict in prompt.conflicts)
                    (
                      title: conflict.title,
                      startMinute: conflict.startMinute!,
                      endMinute: conflict.endMinute!,
                    ),
                ],
                insetPadding: EdgeInsets.all(tokens.space2),
                onDecision: onDecision,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
