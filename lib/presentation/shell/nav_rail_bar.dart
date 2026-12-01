import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../providers/shell_navigation_provider.dart';
import 'brand_mark.dart';
import 'nav_rail_item.dart';

/// Fixed 60px narrow left navigation rail following the Linear desktop shell.
///
/// Only renders time-scale entries currently enabled in [settings]; always
/// keeps Tree Overview and Settings accessible.
class NavRailBar extends StatelessWidget {
  const NavRailBar({
    super.key,
    required this.activeSection,
    required this.onSelect,
    this.settings = AppSettings.defaults,
    this.showDesktopNoteToggle = false,
    this.onToggleDesktopNote,
    this.hasAvailableUpdate = false,
  });

  static const double railWidth = 60.0;

  final AppSection activeSection;
  final ValueChanged<AppSection> onSelect;
  final AppSettings settings;
  final bool showDesktopNoteToggle;
  final VoidCallback? onToggleDesktopNote;
  final bool hasAvailableUpdate;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;

    final List<({AppSection section, String key, IconData icon, bool visible})>
        timeItems =
        <({AppSection section, String key, IconData icon, bool visible})>[
      (
        section: AppSection.day,
        key: 'nav_day',
        icon: Icons.today_outlined,
        visible: settings.dayViewEnabled,
      ),
      (
        section: AppSection.week,
        key: 'nav_week',
        icon: Icons.view_week_outlined,
        visible: settings.weekViewEnabled,
      ),
      (
        section: AppSection.month,
        key: 'nav_month',
        icon: Icons.calendar_month_outlined,
        visible: settings.monthViewEnabled,
      ),
      (
        section: AppSection.year,
        key: 'nav_year',
        icon: Icons.grid_view_outlined,
        visible: settings.yearViewEnabled,
      ),
    ];

    return Container(
      width: railWidth,
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          right: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        children: <Widget>[
          SizedBox(height: tokens.space3),
          const Tooltip(
            message: 'PlanTree',
            child: PlanTreeBrandMark(size: 28),
          ),
          SizedBox(height: tokens.space4),
          for (final item in timeItems)
            if (item.visible) ...<Widget>[
              NavRailItem(
                key: ValueKey<String>(item.key),
                icon: item.icon,
                label: item.section.shortLabel,
                tooltip: item.section.title,
                selected: activeSection == item.section,
                onTap: () => onSelect(item.section),
              ),
              SizedBox(height: tokens.space1),
            ],
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space3,
              vertical: tokens.space2,
            ),
            child: Divider(
              height: tokens.borderWidth,
              thickness: tokens.borderWidth,
              color: tokens.borderSubtle,
            ),
          ),
          NavRailItem(
            key: const ValueKey<String>('nav_tree'),
            icon: Icons.account_tree_outlined,
            label: AppSection.treeReview.shortLabel,
            tooltip: AppSection.treeReview.title,
            selected: activeSection == AppSection.treeReview,
            onTap: () => onSelect(AppSection.treeReview),
          ),
          const Spacer(),
          if (showDesktopNoteToggle && onToggleDesktopNote != null) ...<Widget>[
            NavRailItem(
              key: const ValueKey<String>('nav_desktop_note'),
              icon: settings.desktopNoteEnabled
                  ? Icons.sticky_note_2_rounded
                  : Icons.sticky_note_2_outlined,
              label: '便笺',
              tooltip: settings.desktopNoteEnabled
                  ? '隐藏桌面当日便笺'
                  : '打开桌面当日便笺',
              selected: settings.desktopNoteEnabled,
              onTap: onToggleDesktopNote!,
            ),
            SizedBox(height: tokens.space1),
          ],
          NavRailItem(
            key: const ValueKey<String>('nav_settings'),
            icon: Icons.settings_outlined,
            label: AppSection.settings.shortLabel,
            tooltip: hasAvailableUpdate
                ? '${AppSection.settings.title}（发现新版本）'
                : AppSection.settings.title,
            selected: activeSection == AppSection.settings,
            showBadgeDot: hasAvailableUpdate,
            onTap: () => onSelect(AppSection.settings),
          ),
          SizedBox(height: tokens.space3),
        ],
      ),
    );
  }
}
