import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../domain/models/app_update_models.dart';
import '../providers/app_update_provider.dart';
import '../providers/shell_navigation_provider.dart';
import '../widgets/app_update_dialog.dart';

/// Mounts alongside [WindowCloseHost] inside [PlanTreeApp] to schedule the
/// deferred startup update check and present [showAppUpdateDialog] when a
/// non-skipped, non-snoozed update becomes available.
class AppUpdateHost extends ConsumerStatefulWidget {
  const AppUpdateHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppUpdateHost> createState() => _AppUpdateHostState();
}

class _AppUpdateHostState extends ConsumerState<AppUpdateHost> {
  Timer? _startupTimer;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final DesktopLifecycleService lifecycle =
          ref.read(desktopLifecycleServiceProvider);
      if (lifecycle.launchedMinimized) {
        return;
      }
      final Duration delay = ref.read(appUpdateAutoCheckDelayProvider);
      _startupTimer = Timer(delay, () {
        if (!mounted) return;
        unawaited(ref.read(appUpdateProvider.notifier).runStartupAutoCheckIfDue());
      });
    });
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    _startupTimer = null;
    super.dispose();
  }

  Future<void> _presentDialog() async {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    ref.read(appUpdateProvider.notifier).consumeAutoPrompt();
    try {
      await showAppUpdateDialog(context);
    } finally {
      _dialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      appUpdateProvider.select((AppUpdateState s) => s.pendingAutoPrompt),
      (bool? previous, bool next) {
        if (next && previous != true) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(_presentDialog());
          });
        }
      },
    );
    return widget.child;
  }
}
