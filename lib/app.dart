import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'presentation/shell/app_shell.dart';
import 'presentation/shell/app_update_host.dart';
import 'presentation/shell/window_close_host.dart';

/// Root widget for PlanTree.
class PlanTreeApp extends StatelessWidget {
  const PlanTreeApp({super.key, this.workspace});

  final Widget? workspace;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlanTree',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.crispLight(),
      home: workspace == null
          ? const WindowCloseHost(child: AppUpdateHost(child: AppShell()))
          : AppUpdateHost(child: workspace!),
    );
  }
}
