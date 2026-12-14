import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/app_env.dart';
import 'core/platform/android_backup_file_service.dart';
import 'core/platform/backup_file_service.dart';
import 'core/theme/app_theme.dart';
import 'data/local/app_database.dart';
import 'data/repositories/local_planning_repository.dart';
import 'domain/models/planning_snapshot.dart';
import 'domain/repositories/planning_repository.dart';
import 'presentation/views/planning_preview/preview_workspace.dart';
import 'presentation/widgets/linear_surface_button.dart';

/// The preview never boots the account manager, updater or notification loop.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      child: MaterialApp(
        title: 'PlanTree · 本地规划',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.crispLight(),
        home: const _LocalPreview(),
      ),
    ),
  );
}

final _repository = Provider<PlanningRepository>((ref) {
  final profile = AppEnvironment.current().profile;
  final db = AppDatabase.defaults(name: 'plantree_v3_local_$profile');
  ref.onDispose(() => unawaited(db.close()));
  return LocalPlanningRepository(db);
});

final _startup = FutureProvider<PlanningSnapshot>(
  (ref) => ref.watch(_repository).load(),
);

class _LocalPreview extends ConsumerWidget {
  const _LocalPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(_startup)
      .when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('未能打开独立本地库。请检查存储空间和文件权限。'),
                LinearSurfaceButton(
                  label: '重试',
                  onTap: () => ref.invalidate(_repository),
                ),
              ],
            ),
          ),
        ),
        data: (initial) => PreviewWorkspace(
          files: Platform.isAndroid
              ? const AndroidBackupFileService()
              : const FileSelectorBackupFileService(),
          initial: initial,
          repository: ref.read(_repository),
        ),
      );
}
