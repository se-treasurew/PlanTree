import 'dart:io';

import 'package:file_selector/file_selector.dart';

/// Platform file dialog & UTF-8 I/O boundary for JSON backup export/restore.
///
/// Production uses Flutter's official `file_selector` plugin; tests override
/// this boundary with an in-memory fake.
abstract class BackupFileService {
  Future<String?> pickSaveJsonPath({required String suggestedFileName});

  Future<String?> pickOpenJsonPath();

  Future<void> writeUtf8File(String path, String content);

  Future<String> readUtf8File(String path);
}

class FileSelectorBackupFileService implements BackupFileService {
  const FileSelectorBackupFileService();

  static const XTypeGroup _jsonTypeGroup = XTypeGroup(
    label: 'JSON 备份文件',
    extensions: <String>['json'],
  );

  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) async {
    final FileSaveLocation? location = await getSaveLocation(
      acceptedTypeGroups: const <XTypeGroup>[_jsonTypeGroup],
      suggestedName: suggestedFileName,
      confirmButtonText: '导出备份',
    );
    return location?.path;
  }

  @override
  Future<String?> pickOpenJsonPath() async {
    final XFile? file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[_jsonTypeGroup],
      confirmButtonText: '选择恢复文件',
    );
    return file?.path;
  }

  @override
  Future<void> writeUtf8File(String path, String content) async {
    final File file = File(path);
    await file.writeAsString(content);
  }

  @override
  Future<String> readUtf8File(String path) async {
    final File file = File(path);
    return file.readAsString();
  }
}
