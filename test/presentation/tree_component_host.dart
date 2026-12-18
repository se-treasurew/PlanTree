import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Test retired components without wiring them back into the app shell.
Future<void> showTreeComponent(WidgetTester tester, Widget tree) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
  unawaited(
    navigator.push<void>(
      MaterialPageRoute(builder: (_) => Scaffold(body: tree)),
    ),
  );
  await tester.pumpAndSettle();
}
