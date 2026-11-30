import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import 'period_detail_dialog.dart';

/// Opens the nearest enabled finer workspace, or a detail dialog without
/// moving the date anchor of the workspace behind it.
Future<void> openFinerWorkspace(
  BuildContext context,
  WidgetRef ref, {
  required Granularity from,
  required Granularity detailGranularity,
  required DateTime anchorDate,
}) async {
  final AppSettings settings =
      ref.read(appSettingsStreamProvider).value ?? AppSettings.defaults;
  final Granularity? next = settings.resolveDrillDownGranularity(from);
  if (next != null) {
    ref.read(selectedDateProvider.notifier).selectDate(anchorDate);
    ref
        .read(shellNavigationProvider.notifier)
        .select(AppSection.fromGranularity(next));
    return;
  }

  await showPeriodDetailDialog(
    context,
    granularity: detailGranularity,
    periodKey: detailGranularity.periodKeyForDate(anchorDate),
    anchorDate: anchorDate,
  );
}
