import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'presentation/shell/app_shell.dart';

/// Root widget for PlanTree.
class PlanTreeApp extends StatelessWidget {
  const PlanTreeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlanTree',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.crispLight(),
      home: const AppShell(),
    );
  }
}
