import 'package:material_ui/material_ui.dart';

import 'core/platform/backup_file_service.dart';
import 'core/platform/planning_lab_host.dart';
import 'core/theme/app_theme.dart';
import 'data/sync/local_planning_lab.dart';
import 'presentation/views/planning_preview/planning_lab_page.dart';

/// This entry cannot load production profiles, timers or system reminders.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Widget home;
  try {
    final host = await PlanningLabHost.open();
    home = PlanningLabPage(
      lab: LocalPlanningLab(host),
      files: const FileSelectorBackupFileService(),
    );
  } on Object {
    runApp(
      _application(
        const Scaffold(
          body: Center(child: Text('请从项目根目录的 PlanTree-P4-Sync 快捷方式启动双端演练。')),
        ),
      ),
    );
    return;
  }
  runApp(_application(home));
}

Widget _application(Widget home) => MaterialApp(
  title: 'PlanTree · 双端演练',
  debugShowCheckedModeBanner: false,
  theme: AppTheme.crispLight(),
  home: home,
);
