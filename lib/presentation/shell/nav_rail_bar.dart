import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../providers/shell_navigation_provider.dart';
import 'brand_mark.dart';
import 'nav_rail_item.dart';

/// Fixed 60px narrow left navigation rail following the Linear desktop shell.
class NavRailBar extends StatelessWidget {
  const NavRailBar({
    super.key,
    required this.activeSection,
    required this.onSelect,
  });

  static const double railWidth = 60.0;

  final AppSection activeSection;
  final ValueChanged<AppSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;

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
          NavRailItem(
            key: const ValueKey<String>('nav_day'),
            icon: Icons.today_outlined,
            label: AppSection.day.shortLabel,
            tooltip: AppSection.day.title,
            selected: activeSection == AppSection.day,
            onTap: () => onSelect(AppSection.day),
          ),
          SizedBox(height: tokens.space1),
          NavRailItem(
            key: const ValueKey<String>('nav_week'),
            icon: Icons.view_week_outlined,
            label: AppSection.week.shortLabel,
            tooltip: AppSection.week.title,
            selected: activeSection == AppSection.week,
            onTap: () => onSelect(AppSection.week),
          ),
          SizedBox(height: tokens.space1),
          NavRailItem(
            key: const ValueKey<String>('nav_month'),
            icon: Icons.calendar_month_outlined,
            label: AppSection.month.shortLabel,
            tooltip: AppSection.month.title,
            selected: activeSection == AppSection.month,
            onTap: () => onSelect(AppSection.month),
          ),
          SizedBox(height: tokens.space1),
          NavRailItem(
            key: const ValueKey<String>('nav_year'),
            icon: Icons.grid_view_outlined,
            label: AppSection.year.shortLabel,
            tooltip: AppSection.year.title,
            selected: activeSection == AppSection.year,
            onTap: () => onSelect(AppSection.year),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space3,
              vertical: tokens.space3,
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
          NavRailItem(
            key: const ValueKey<String>('nav_settings'),
            icon: Icons.settings_outlined,
            label: AppSection.settings.shortLabel,
            tooltip: AppSection.settings.title,
            selected: activeSection == AppSection.settings,
            onTap: () => onSelect(AppSection.settings),
          ),
          SizedBox(height: tokens.space3),
        ],
      ),
    );
  }
}
