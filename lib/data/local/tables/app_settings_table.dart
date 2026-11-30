import 'package:drift/drift.dart';

/// SQLite `app_settings` key-value table storing boolean switches (`0` / `1`).
@DataClassName('AppSettingRow')
class AppSettingsEntries extends Table {
  @override
  String get tableName => 'app_settings';

  TextColumn get key => text()();

  IntColumn get value => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};

  @override
  List<String> get customConstraints => const <String>[
        'CHECK (value IN (0, 1))',
      ];
}
