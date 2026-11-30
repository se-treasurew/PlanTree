import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/domain/ has zero Flutter, Material, Drift, or desktop plugin imports', () {
    final Directory domainDir = Directory('lib/domain');
    expect(domainDir.existsSync(), isTrue);

    final List<String> forbiddenPrefixes = <String>[
      'package:flutter/',
      'package:material_ui/',
      'package:drift/',
      'package:drift_flutter/',
      'package:window_manager/',
      'package:tray_manager/',
      'package:local_notifier/',
      'package:launch_at_startup/',
      'package:file_selector/',
    ];

    final List<String> violations = <String>[];
    for (final FileSystemEntity entity in domainDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      final String content = entity.readAsStringSync();
      for (final String prefix in forbiddenPrefixes) {
        if (content.contains("'$prefix") || content.contains('"$prefix')) {
          violations.add('${entity.path} imports $prefix');
        }
      }
    }

    expect(violations, isEmpty, reason: violations.join('\n'));
  });
}
