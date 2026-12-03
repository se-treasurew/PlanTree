import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/screen_orientation_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../widgets/linear_surface_button.dart';

enum MobileTreeOrientationPreference {
  automatic('自动', Icons.screen_rotation_outlined),
  horizontal('横向', Icons.swap_horiz),
  vertical('纵向', Icons.swap_vert);

  const MobileTreeOrientationPreference(this.label, this.icon);

  final String label;
  final IconData icon;

  TreeGraphOrientation resolve(Orientation screenOrientation) => switch (this) {
    MobileTreeOrientationPreference.automatic =>
      screenOrientation == Orientation.landscape
          ? TreeGraphOrientation.horizontal
          : TreeGraphOrientation.vertical,
    MobileTreeOrientationPreference.horizontal =>
      TreeGraphOrientation.horizontal,
    MobileTreeOrientationPreference.vertical => TreeGraphOrientation.vertical,
  };
}

/// Retains the mobile selection when navigating within the current workspace.
class MobileTreeOrientationNotifier
    extends Notifier<MobileTreeOrientationPreference> {
  @override
  MobileTreeOrientationPreference build() =>
      MobileTreeOrientationPreference.automatic;

  void select(MobileTreeOrientationPreference preference) => state = preference;
}

final mobileTreeOrientationPreferenceProvider =
    NotifierProvider<
      MobileTreeOrientationNotifier,
      MobileTreeOrientationPreference
    >(MobileTreeOrientationNotifier.new);

class MobileTreeScreenOrientationNotifier
    extends Notifier<ScreenOrientationPreference> {
  @override
  ScreenOrientationPreference build() => ScreenOrientationPreference.system;

  void select(ScreenOrientationPreference preference) => state = preference;
}

final mobileTreeScreenOrientationPreferenceProvider =
    NotifierProvider<
      MobileTreeScreenOrientationNotifier,
      ScreenOrientationPreference
    >(MobileTreeScreenOrientationNotifier.new);

class MobileTreeFocusState {
  const MobileTreeFocusState({
    this.taskId,
    this.requestId = 0,
    this.retainZoom = false,
  });

  final String? taskId;
  final int requestId;
  final bool retainZoom;
}

class MobileTreeFocusNotifier extends Notifier<MobileTreeFocusState> {
  @override
  MobileTreeFocusState build() => const MobileTreeFocusState();

  void select(String? taskId, {bool bumpRequest = false, bool retainZoom = false}) {
    state = MobileTreeFocusState(
      taskId: taskId,
      requestId: bumpRequest ? state.requestId + 1 : state.requestId,
      retainZoom: retainZoom,
    );
  }
}

final mobileTreeFocusProvider =
    NotifierProvider<MobileTreeFocusNotifier, MobileTreeFocusState>(
      MobileTreeFocusNotifier.new,
    );

class MobileGoalTreeOrientationButton extends ConsumerWidget {
  const MobileGoalTreeOrientationButton({
    super.key,
    required this.showGraphOptions,
  });

  final bool showGraphOptions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MobileTreeOrientationPreference? graph = showGraphOptions
        ? ref.watch(mobileTreeOrientationPreferenceProvider)
        : null;
    return LinearSurfaceButton(
      key: const ValueKey<String>('mobile_tree_orientation'),
      icon: graph?.icon ?? Icons.screen_rotation_outlined,
      tooltip: graph == null ? '屏幕方向' : '树形图布局与屏幕方向',
      compact: true,
      touchTarget: true,
      onTap: () => _showOptions(context, ref, graph),
    );
  }

  Future<void> _showOptions(
    BuildContext context,
    WidgetRef ref,
    MobileTreeOrientationPreference? graph,
  ) async {
    final AppTokens tokens = context.tokens;
    final ScreenOrientationPreference screen = ref.read(
      mobileTreeScreenOrientationPreferenceProvider,
    );
    final Object? selection = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      isScrollControlled: true,
      useSafeArea: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
      ),
      builder: (BuildContext sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
        ),
        child: SafeArea(
          top: false,
          child: ListView(
            key: const ValueKey<String>('mobile_tree_orientation_options'),
            shrinkWrap: true,
            padding: EdgeInsets.symmetric(vertical: tokens.space2),
            children: <Widget>[
              if (graph != null) ...<Widget>[
                _sectionTitle(sheetContext, '树形图布局'),
                for (final MobileTreeOrientationPreference option
                    in MobileTreeOrientationPreference.values)
                  _choice(
                    sheetContext,
                    key: 'mobile_tree_orientation_${option.name}',
                    label: option.label,
                    icon: option.icon,
                    subtitle:
                        option == MobileTreeOrientationPreference.automatic
                        ? '按当前屏幕方向布局'
                        : null,
                    selected: option == graph,
                    value: option,
                  ),
              ],
              _sectionTitle(sheetContext, '屏幕方向'),
              for (final ScreenOrientationPreference option
                  in ScreenOrientationPreference.values)
                _choice(
                  sheetContext,
                  key: 'mobile_tree_screen_orientation_${option.name}',
                  label: switch (option) {
                    ScreenOrientationPreference.system => '跟随系统',
                    ScreenOrientationPreference.portrait => '竖屏',
                    ScreenOrientationPreference.landscape => '横屏',
                  },
                  icon: switch (option) {
                    ScreenOrientationPreference.system =>
                      Icons.screen_rotation_outlined,
                    ScreenOrientationPreference.portrait =>
                      Icons.stay_current_portrait,
                    ScreenOrientationPreference.landscape =>
                      Icons.stay_current_landscape,
                  },
                  selected: option == screen,
                  value: option,
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    switch (selection) {
      case final MobileTreeOrientationPreference option:
        ref
            .read(mobileTreeOrientationPreferenceProvider.notifier)
            .select(option);
      case final ScreenOrientationPreference option:
        ref
            .read(mobileTreeScreenOrientationPreferenceProvider.notifier)
            .select(option);
    }
  }

  Widget _sectionTitle(BuildContext context, String title) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space4,
        vertical: tokens.space2,
      ),
      child: Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
    );
  }

  Widget _choice(
    BuildContext context, {
    required String key,
    required String label,
    required IconData icon,
    String? subtitle,
    required bool selected,
    required Object value,
  }) {
    final AppTokens tokens = context.tokens;
    return ListTile(
      key: ValueKey<String>(key),
      minTileHeight: tokens.touchTargetMin,
      leading: Icon(icon, color: tokens.textSecondary),
      title: Text(label),
      subtitle: subtitle == null ? null : Text(subtitle),
      selected: selected,
      selectedColor: tokens.accentPrimary,
      trailing: selected
          ? Icon(Icons.check, color: tokens.accentPrimary)
          : null,
      onTap: () => Navigator.pop(context, value),
    );
  }
}
