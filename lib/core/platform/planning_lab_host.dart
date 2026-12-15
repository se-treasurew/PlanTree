import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../config/app_env.dart';

/// Read only the profile, ephemeral port and disposable test credentials
/// set by start_planning_preview.ps1. Never fall back to the production URL.
final class PlanningLabHost {
  PlanningLabHost._(
    this.root,
    this.label,
    this.port,
    this._password,
    this.deviceId,
  );
  final Directory root;
  final String label;
  final int port;
  final String _password;
  final String deviceId;
  Uri get server => Uri(scheme: 'http', host: '127.0.0.1', port: port);
  String get password => _password;
  File get database => File('${root.path}/device-$label.sqlite');
  File get backup => File('${root.path}/before-upgrade-$label.json');

  static Future<PlanningLabHost> open() async {
    if (!Platform.isWindows) throw UnsupportedError('Windows preview only');
    final label = switch (AppEnvironment.current().profile) {
      'dev-v3-p4-a' => 'A',
      'dev-v3-p4-b' => 'B',
      _ => throw const FormatException('Missing isolated profile'),
    };
    return forDevice(
      root: Directory(
        '${File(Platform.resolvedExecutable).parent.path}/p4-data',
      ),
      label: label,
      port: int.parse(Platform.environment['PLANTREE_LAB_PORT']!),
      password: Platform.environment['PLANTREE_LAB_PASSWORD']!,
    );
  }

  /// Each device keeps its own identity across restarts of the local lab.
  static Future<PlanningLabHost> forDevice({
    required Directory root,
    required String label,
    required int port,
    required String password,
  }) async {
    if ((label != 'A' && label != 'B') ||
        port < 1024 ||
        port > 65535 ||
        password.length < 32 ||
        !await File('${root.path}/lab.xml').exists()) {
      throw const FormatException('Missing preview launcher');
    }
    final device = File('${root.path}/device-$label.id');
    if (!await device.exists()) {
      await device.writeAsString(const Uuid().v7(), flush: true);
    }
    return PlanningLabHost._(
      root,
      label,
      port,
      password,
      await device.readAsString(),
    );
  }

  Future<void> writeBackup(Map<String, dynamic> payload) async {
    final text = jsonEncode(payload);
    await backup.writeAsString(text, flush: true);
    if (await backup.readAsString() != text) {
      throw const FileSystemException('备份回读校验失败');
    }
  }

  /// Ask only the dedicated launcher to restore a fresh online snapshot.
  /// No server management endpoint or user-supplied path is exposed.
  Future<void> restore() async {
    final signal = File('${root.path}/restore.request');
    final id = const Uuid().v7();
    await signal.create(exclusive: true);
    await signal.writeAsString(id, flush: true);
    final done = File('${root.path}/restore.result');
    for (var i = 0; i < 150; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (await done.exists()) {
        final value = (await done.readAsString()).trim();
        if (value == '$id ok') return;
        if (value == '$id failed') break;
      }
    }
    throw const FileSystemException('演练服务未确认恢复');
  }
}
