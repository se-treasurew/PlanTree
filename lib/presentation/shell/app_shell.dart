import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../providers/day_view_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../views/day/day_view.dart';
import '../views/section_placeholder_view.dart';
import 'nav_rail_bar.dart';

class QuickAddTaskIntent extends Intent {
  const QuickAddTaskIntent();
}

class JumpToTodayIntent extends Intent {
  const JumpToTodayIntent();
}

class PreviousPeriodIntent extends Intent {
  const PreviousPeriodIntent();
}

class NextPeriodIntent extends Intent {
  const NextPeriodIntent();
}

class DismissOverlayIntent extends Intent {
  const DismissOverlayIntent();
}

/// Top-level desktop shell wiring window-scoped shortcuts, narrow left
/// navigation, and the active full-width workspace.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  static const Map<ShortcutActivator, Intent> _shortcuts =
      <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.keyN, control: true):
        QuickAddTaskIntent(),
    SingleActivator(LogicalKeyboardKey.keyT, control: true):
        JumpToTodayIntent(),
    SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
        PreviousPeriodIntent(),
    SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
        NextPeriodIntent(),
    SingleActivator(LogicalKeyboardKey.escape): DismissOverlayIntent(),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final AppSection activeSection = ref.watch(shellNavigationProvider);

    return Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          QuickAddTaskIntent: CallbackAction<QuickAddTaskIntent>(
            onInvoke: (_) {
              ref
                  .read(lastShortcutActionProvider.notifier)
                  .record('Ctrl+N 快速新增');
              if (activeSection == AppSection.day) {
                ref.read(quickAddFocusSignalProvider.notifier).requestFocus();
              }
              return null;
            },
          ),
          JumpToTodayIntent: CallbackAction<JumpToTodayIntent>(
            onInvoke: (_) {
              ref
                  .read(lastShortcutActionProvider.notifier)
                  .record('Ctrl+T 回到今天');
              if (activeSection == AppSection.day) {
                ref.read(selectedDateProvider.notifier).goToToday();
              }
              return null;
            },
          ),
          PreviousPeriodIntent: CallbackAction<PreviousPeriodIntent>(
            onInvoke: (_) {
              ref
                  .read(lastShortcutActionProvider.notifier)
                  .record('Alt+← 上一周期');
              if (activeSection == AppSection.day) {
                ref.read(selectedDateProvider.notifier).shiftDays(-1);
              }
              return null;
            },
          ),
          NextPeriodIntent: CallbackAction<NextPeriodIntent>(
            onInvoke: (_) {
              ref
                  .read(lastShortcutActionProvider.notifier)
                  .record('Alt+→ 下一周期');
              if (activeSection == AppSection.day) {
                ref.read(selectedDateProvider.notifier).shiftDays(1);
              }
              return null;
            },
          ),
          DismissOverlayIntent: CallbackAction<DismissOverlayIntent>(
            onInvoke: (_) {
              ref.read(lastShortcutActionProvider.notifier).clear();
              Navigator.of(context).maybePop();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: tokens.bgSurface,
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                NavRailBar(
                  activeSection: activeSection,
                  onSelect: (AppSection section) {
                    ref.read(shellNavigationProvider.notifier).select(section);
                  },
                ),
                Expanded(
                  child: activeSection == AppSection.day
                      ? const DayView()
                      : SectionPlaceholderView(section: activeSection),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
