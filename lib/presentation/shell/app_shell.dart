import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/app_update_models.dart';
import '../../domain/models/granularity.dart';
import '../../domain/repositories/account_sync_controller.dart';
import '../providers/account_sync_providers.dart';
import '../providers/app_update_provider.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../providers/workspace_providers.dart';
import '../views/day/day_view.dart';
import '../views/month/month_view.dart';
import '../views/planning_preview/calendar_history.dart';
import '../views/planning_preview/workspace_tree.dart';
import '../views/settings/settings_view.dart';
import '../views/tree_review/tree_review_view.dart';
import '../views/week/week_view.dart';
import '../views/year/year_view.dart';
import '../widgets/relation_tree_drawer.dart';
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

/// Top-level desktop shell wiring window-scoped shortcuts, dynamic narrow left
/// navigation, active workspace view, and the right-side attribution tree drawer.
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

  void _shiftActivePeriod(WidgetRef ref, AppSection activeSection, int delta) {
    final SelectedDateNotifier notifier = ref.read(
      selectedDateProvider.notifier,
    );
    switch (activeSection.granularity) {
      case Granularity.day:
        notifier.shiftDays(delta);
      case Granularity.week:
        notifier.shiftWeeks(delta);
      case Granularity.month:
        notifier.shiftMonths(delta);
      case Granularity.year:
        notifier.shiftYears(delta);
      case null:
        break;
    }
  }

  Widget _buildWorkspace(AppSection section) {
    final view = switch (section) {
      AppSection.day => const DayView(),
      AppSection.week => const WeekView(),
      AppSection.month => const MonthView(),
      AppSection.year => const YearView(),
      AppSection.treeReview => const WorkspaceTree(classic: TreeReviewView()),
      AppSection.settings => const SettingsView(),
    };
    return section.granularity == null
        ? view
        : PlanningCalendar(granularity: section.granularity!, child: view);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final bool desktopSupported = ref
        .watch(desktopLifecycleServiceProvider)
        .isDesktopSupported;
    final bool hasAvailableUpdate = ref.watch(
      appUpdateProvider.select((AppUpdateState s) => s.hasUnignoredUpdate),
    );
    final AccountSyncController? syncController = ref.watch(
      accountSyncControllerProvider,
    );
    final AccountSyncState? syncState = syncController == null
        ? null
        : (ref.watch(accountSyncStateProvider).value ?? syncController.state);
    final int syncConflictCount = syncState?.account == null
        ? 0
        : ref.watch(accountSyncConflictsProvider).value?.length ?? 0;
    final AppSection rawSection = ref.watch(shellNavigationProvider);
    final AppSection activeSection = AppSection.resolveForSettings(
      rawSection,
      settings,
    );

    ref.listen<AsyncValue<AppSettings>>(appSettingsStreamProvider, (
      _,
      AsyncValue<AppSettings> next,
    ) {
      final AppSettings? loaded = next.value;
      if (loaded == null) {
        return;
      }
      final AppSection current = ref.read(shellNavigationProvider);
      final AppSection resolved = AppSection.resolveForSettings(
        current,
        loaded,
      );
      if (resolved != current) {
        ref.read(shellNavigationProvider.notifier).select(resolved);
      }
    });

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
              if (activeSection.granularity != null) {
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
              _shiftActivePeriod(ref, activeSection, -1);
              return null;
            },
          ),
          NextPeriodIntent: CallbackAction<NextPeriodIntent>(
            onInvoke: (_) {
              ref
                  .read(lastShortcutActionProvider.notifier)
                  .record('Alt+→ 下一周期');
              _shiftActivePeriod(ref, activeSection, 1);
              return null;
            },
          ),
          DismissOverlayIntent: CallbackAction<DismissOverlayIntent>(
            onInvoke: (_) {
              ref.read(lastShortcutActionProvider.notifier).clear();
              if (ref.read(relationDrawerTaskIdProvider) != null) {
                ref.read(relationDrawerTaskIdProvider.notifier).close();
                return null;
              }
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
                  settings: settings,
                  showDesktopNoteToggle: desktopSupported,
                  hasAvailableUpdate: hasAvailableUpdate,
                  syncState: syncState,
                  syncConflictCount: syncConflictCount,
                  onToggleDesktopNote: () {
                    ref
                        .read(settingsActionsProvider)
                        .setDesktopNoteEnabled(!settings.desktopNoteEnabled);
                  },
                  onSelect: (AppSection section) {
                    ref.read(shellNavigationProvider.notifier).select(section);
                  },
                ),
                Expanded(child: _buildWorkspace(activeSection)),
                const RelationTreeDrawer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
