import 'dart:async';

import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/screen_orientation_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/app_settings.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../views/planning_preview/calendar_history.dart';
import '../views/planning_preview/workspace_tree.dart';
import '../views/settings/settings_view.dart';
import 'mobile_bottom_navigation.dart';
import 'mobile_exit_dialog.dart';
import 'mobile_goal_tree.dart';
import 'mobile_goal_tree_orientation.dart';
import 'mobile_period_view.dart';

final _workspaceScreenOrientationProvider =
    Provider.autoDispose<ScreenOrientationPreference>(
      (Ref ref) => ref.watch(shellNavigationProvider) == AppSection.treeReview
          ? ref.watch(mobileTreeScreenOrientationPreferenceProvider)
          : ScreenOrientationPreference.system,
    );

/// Touch workspace shared by Android phones and tablets.
class MobileWorkspace extends ConsumerStatefulWidget {
  const MobileWorkspace({super.key, this.platformSettings});

  final Widget? platformSettings;

  @override
  ConsumerState<MobileWorkspace> createState() => _MobileWorkspaceState();
}

class _MobileWorkspaceState extends ConsumerState<MobileWorkspace> {
  AppSection _lastCalendar = AppSection.day;
  bool _confirmingExit = false;
  late final AppLifecycleListener _lifecycle;

  void _refreshToday() {
    if (!mounted) return;
    final now = ref.read(localClockProvider)();
    if (PeriodKeyUtils.dateOnly(now) != ref.read(localCalendarDayProvider)) {
      ref.invalidate(localCalendarDayProvider);
    }
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshToday);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshToday());
    ref.listenManual(_workspaceScreenOrientationProvider, (
      _,
      ScreenOrientationPreference preference,
    ) {
      ScreenOrientationService.instance.request(this, preference);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    ScreenOrientationService.instance.release(this);
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (_confirmingExit || ModalRoute.of(context)?.isCurrent != true) return;
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    _confirmingExit = true;
    try {
      final bool exit = await showMobileExitDialog(context);
      if (exit && mounted) await SystemNavigator.pop();
    } finally {
      _confirmingExit = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final AppSection section = AppSection.resolveForSettings(
      ref.watch(shellNavigationProvider),
      settings,
    );
    final ShellNavigationNotifier navigation = ref.read(
      shellNavigationProvider.notifier,
    );
    void openSection(AppSection destination) {
      if (section.granularity != null) _lastCalendar = section;
      navigation.select(destination);
    }

    final bool landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final bool useSideRail = landscape && !keyboardVisible;
    final Widget content = switch (section) {
      AppSection.settings => SettingsView(
        showDesktopSections: false,
        platformSettings: widget.platformSettings,
      ),
      AppSection.treeReview => const WorkspaceTree(
        classic: MobileGoalTree(),
        mobile: true,
      ),
      _ => PlanningCalendar(
        granularity: section.granularity!,
        child: MobilePeriodView(
          granularity: section.granularity!,
          keyboardVisible: keyboardVisible,
        ),
      ),
    };
    final Widget bodyContent = section == AppSection.treeReview
        ? content
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: content,
            ),
          );

    final Widget nav = MobileBottomNavigation(
      section: section,
      lastCalendar: _lastCalendar,
      settings: settings,
      onSelect: openSection,
      vertical: useSideRail,
    );
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) unawaited(_handleBack());
      },
      child: Scaffold(
        backgroundColor: tokens.bgCanvas,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (useSideRail) nav,
            Expanded(
              key: const ValueKey('mobile_workspace_body'),
              child: SafeArea(
                left: !useSideRail,
                bottom: useSideRail,
                child: bodyContent,
              ),
            ),
          ],
        ),
        bottomNavigationBar: keyboardVisible || useSideRail ? null : nav,
      ),
    );
  }
}
