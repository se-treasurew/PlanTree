import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../views/settings/settings_view.dart';
import 'mobile_goal_tree.dart';
import 'mobile_period_view.dart';

/// Touch workspace shared by Android phones and tablets.
class MobileWorkspace extends ConsumerWidget {
  const MobileWorkspace({super.key, this.platformSettings});

  final Widget? platformSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final AppSection section = AppSection.resolveForSettings(
      ref.watch(shellNavigationProvider),
      settings,
    );
    final ShellNavigationNotifier navigation = ref.read(
      shellNavigationProvider.notifier,
    );
    return Scaffold(
      backgroundColor: tokens.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: switch (section) {
              AppSection.settings => SettingsView(
                showDesktopSections: false,
                platformSettings: platformSettings,
              ),
              AppSection.treeReview => const MobileGoalTree(),
              _ => MobilePeriodView(granularity: section.granularity!),
            },
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          border: Border(
            top: BorderSide(
              width: tokens.borderWidth,
              color: tokens.borderSubtle,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.symmetric(horizontal: tokens.space2),
          child: Row(
            children: <Widget>[
              _Destination(
                key: const ValueKey<String>('mobile_nav_calendar'),
                label: '日历',
                icon: Icons.calendar_month_outlined,
                selected: section.granularity != null,
                onTap: () {
                  if (section.granularity == null) {
                    navigation.select(
                      AppSection.fromGranularity(
                        settings.defaultStartupGranularity,
                      ),
                    );
                  }
                },
              ),
              _Destination(
                key: const ValueKey<String>('mobile_nav_tree'),
                label: '目标树',
                icon: Icons.account_tree_outlined,
                selected: section == AppSection.treeReview,
                onTap: () => navigation.select(AppSection.treeReview),
              ),
              _Destination(
                key: const ValueKey<String>('mobile_nav_settings'),
                label: '设置',
                icon: Icons.settings_outlined,
                selected: section == AppSection.settings,
                onTap: () => navigation.select(AppSection.settings),
              ),
            ],
          ),
        ),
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
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color foreground = selected
        ? tokens.accentPrimary
        : tokens.textSecondary;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.all(tokens.space1),
        child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected ? tokens.bgSelected : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: InkWell(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.space2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(icon, size: 21, color: foreground),
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: foreground),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
