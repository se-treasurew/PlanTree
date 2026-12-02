import 'package:flutter/services.dart';

import 'backup_file_service.dart';

/// Uses Android's document picker for export and file_selector for restore.
class AndroidBackupFileService implements BackupFileService {
  const AndroidBackupFileService({
    this.channel = const MethodChannel('com.plantree.app/backup'),
  });

  final MethodChannel channel;
  static const FileSelectorBackupFileService _reader =
      FileSelectorBackupFileService();

  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) =>
      channel.invokeMethod<String>('pick', <String, String>{
        'name': suggestedFileName,
      });

  @override
  Future<void> writeUtf8File(String path, String content) =>
      channel.invokeMethod<void>('write', <String, String>{
        'uri': path,
        'content': content,
      });

  @override
  Future<String?> pickOpenJsonPath() => _reader.pickOpenJsonPath();

  @override
  Future<String> readUtf8File(String path) => _reader.readUtf8File(path);
}
