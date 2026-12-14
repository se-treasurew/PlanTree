import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/repositories/account_sync_controller.dart';
import '../../domain/services/sync_engine.dart';
import '../providers/account_sync_providers.dart';
import '../providers/shell_navigation_provider.dart';

class MobileBottomNavigation extends ConsumerWidget {
  const MobileBottomNavigation({
    super.key,
    required this.section,
    required this.lastCalendar,
    required this.settings,
    required this.onSelect,
    this.vertical = false,
  });

  final AppSection section;
  final AppSection lastCalendar;
  final AppSettings settings;
  final ValueChanged<AppSection> onSelect;
  final bool vertical;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final AccountSyncController? controller = ref.watch(
      accountSyncControllerProvider,
    );
    final AccountSyncState? syncState = controller == null
        ? null
        : (ref.watch(accountSyncStateProvider).value ?? controller.state);
    final bool configured = syncState?.account != null;
    final List<SyncConflictItem> conflicts = configured && !syncState!.changing
        ? ref.watch(accountSyncConflictsProvider).value ??
              const <SyncConflictItem>[]
        : const <SyncConflictItem>[];
    final bool syncAttention =
        configured &&
        (syncState?.sync.phase == SyncPhase.needsAttention ||
            syncState?.sync.error != null ||
            conflicts.isNotEmpty);

    final List<Widget> items = <Widget>[
      _Destination(
        key: const ValueKey<String>('mobile_nav_calendar'),
        label: '日历',
        icon: Icons.calendar_month_outlined,
        selected: section.granularity != null,
        vertical: vertical,
        onTap: () {
          if (section.granularity == null) {
            onSelect(AppSection.resolveForSettings(lastCalendar, settings));
          }
        },
      ),
      _Destination(
        key: const ValueKey<String>('mobile_nav_tree'),
        label: '目标树',
        icon: Icons.account_tree_outlined,
        selected: section == AppSection.treeReview,
        vertical: vertical,
        onTap: () => onSelect(AppSection.treeReview),
      ),
      _Destination(
        key: const ValueKey<String>('mobile_nav_settings'),
        label: '设置',
        icon: Icons.settings_outlined,
        selected: section == AppSection.settings,
        showAttention: syncAttention,
        vertical: vertical,
        onTap: () => onSelect(AppSection.settings),
      ),
    ];

    final BorderSide divider = BorderSide(
      width: tokens.borderWidth,
      color: tokens.borderSubtle,
    );
    if (vertical) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          border: Border(right: divider),
        ),
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: 64,
            child: Center(
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: tokens.space1,
                  children: items,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(top: divider),
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.symmetric(horizontal: tokens.space2),
        child: Row(children: items),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.showAttention = false,
    this.vertical = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool showAttention;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color foreground = selected
        ? tokens.accentPrimary
        : tokens.textSecondary;
    final Widget item = Padding(
      padding: EdgeInsets.all(tokens.space1),
      child: Semantics(
        selected: selected,
        button: true,
        hint: showAttention ? '同步需要处理' : null,
        child: Material(
          color: selected ? tokens.bgSelected : tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: InkWell(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            onTap: onTap,
            child: Container(
              constraints: BoxConstraints(
                minWidth: tokens.touchTargetMin,
                minHeight: tokens.touchTargetMin,
              ),
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space1,
                vertical: tokens.space2,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Icon(icon, size: 21, color: foreground),
                      if (showAttention)
                        Positioned(
                          right: -4,
                          top: -3,
                          child: Container(
                            key: const ValueKey<String>(
                              'mobile_nav_sync_attention',
                            ),
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: tokens.semanticOverdue,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: foreground),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return vertical ? item : Expanded(child: item);
  }
}
