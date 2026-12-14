import 'package:material_ui/material_ui.dart';

import 'core/platform/backup_file_service.dart';
import 'core/theme/app_theme.dart';
import 'presentation/views/planning_preview/preview_workspace.dart';

/// P1 has no database, session, reminder, update or desktop-note startup.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PlanTree · 双树原型',
      theme: AppTheme.crispLight(),
      home: const PreviewWorkspace(files: FileSelectorBackupFileService()),
    ),
  );
}
