import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

part 'settings_toggle_row.dart';

/// The mobile workspace uses the same settings and actions as the desktop.
/// This scope also covers the platform-specific permission rows.
class SettingsLayout extends InheritedWidget {
  const SettingsLayout({super.key, required this.touch, required super.child});

  final bool touch;

  static bool isTouch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsLayout>()?.touch ??
      Theme.of(context).platform == TargetPlatform.android;

  @override
  bool updateShouldNotify(SettingsLayout oldWidget) => touch != oldWidget.touch;
}

/// Linear-style grouped settings section: crisp eyebrow header above a flat
/// white `1px`-bordered `8px`-radius card with automatic `1px` inset dividers.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    this.trailing,
    required this.children,
  });

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.space1,
            0,
            tokens.space1,
            tokens.space2,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.space3,
            runSpacing: tokens.space1,
            children: <Widget>[
              Text(
                title,
                style: textTheme.titleSmall?.copyWith(
                  color: tokens.textSecondary,
                  letterSpacing: 0.4,
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            border: Border.all(
              color: tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusLg - 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < children.length; i++) ...<Widget>[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: tokens.borderWidth,
                      thickness: tokens.borderWidth,
                      indent: tokens.space4,
                      endIndent: tokens.space4,
                      color: tokens.borderSubtle,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Keep touch switches beside their labels. Let larger actions wrap below.
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.label,
    this.description,
    this.accentDescription = false,
    this.mutedLabel = false,
    this.inlineControl = false,
    required this.trailing,
    this.footer,
  });

  final String label;
  final String? description;
  final bool accentDescription;
  final bool mutedLabel;
  final bool inlineControl;
  final Widget trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touch = SettingsLayout.isTouch(context);
    final Widget labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: mutedLabel ? tokens.textSecondary : tokens.textPrimary,
          ),
        ),
        if (description != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            description!,
            style: textTheme.labelSmall?.copyWith(
              fontSize: touch ? 11.5 : null,
              color: accentDescription
                  ? tokens.accentPrimary
                  : tokens.textSecondary,
            ),
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: touch ? tokens.space3 : tokens.space4,
        vertical: touch && inlineControl ? tokens.space2 : tokens.space3,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stack =
              !(inlineControl && touch) &&
              (constraints.maxWidth < 460 ||
                  MediaQuery.textScalerOf(context).scale(1) >= 1.5);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (stack) ...<Widget>[
                labelBlock,
                SizedBox(height: tokens.space2),
                Align(alignment: Alignment.centerLeft, child: trailing),
              ] else
                Row(
                  children: <Widget>[
                    Expanded(child: labelBlock),
                    SizedBox(width: touch ? tokens.space2 : tokens.space4),
                    trailing,
                  ],
                ),
              if (footer != null) ...<Widget>[
                SizedBox(height: tokens.space2),
                footer!,
              ],
            ],
          );
        },
      ),
    );
  }
}
