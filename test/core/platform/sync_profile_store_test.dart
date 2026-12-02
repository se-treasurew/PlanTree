import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/core/platform/sync_profile_store.dart';
import 'package:plantree/domain/models/sync_profile.dart';

void main() {
  test('profiles persist identity and keep credentials out of JSON', () async {
    final Directory dir = await Directory.systemTemp.createTemp('pt_profile_');
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}${Platform.pathSeparator}profile.json');
    final _MemoryVault vault = _MemoryVault();
    final SyncProfileStore store = SyncProfileStore(
      metadata: file,
      vault: vault,
      environment: AppEnvironment.resolve(isReleaseBuild: true),
    );
    final SyncProfile offline = await store.loadOrCreate();
    final SyncAccount account = SyncAccount(
      server: Uri.parse('http://192.168.1.20:8080'),
      userId: 'user',
      username: 'planner',
      email: 'planner@example.com',
      allowInsecureHttp: true,
    );
    await store.writeRefresh(account, 'synthetic-refresh-credential');
    await store.save(
      SyncProfile(
        deviceId: offline.deviceId,
        activeAccount: account,
        lastServer: account.server,
        lastUsername: account.username,
        lastAllowInsecureHttp: account.allowInsecureHttp,
      ),
    );
    final SyncProfile restored = await store.loadOrCreate();
    expect(restored.deviceId, offline.deviceId);
    expect(restored.activeAccount?.userId, account.userId);
    expect(restored.activeAccount?.email, 'planner@example.com');
    expect(restored.lastServer, account.server);
    expect(restored.lastUsername, account.username);
    expect(restored.lastAllowInsecureHttp, isTrue);
    expect(restored.activeAccount?.server, account.server);
    expect(restored.activeAccount?.allowInsecureHttp, isTrue);
    expect(
      await file.readAsString(),
      isNot(contains('synthetic-refresh-credential')),
    );
    expect(await store.readRefresh(account), 'synthetic-refresh-credential');

    final SyncAccount otherServer = SyncAccount(
      server: Uri.parse('https://other.example.invalid'),
      userId: account.userId,
      username: account.username,
    );
    expect(store.databaseName(account), isNot(store.databaseName(otherServer)));
    expect(await store.readRefresh(otherServer), isNull);
    await store.writeRefresh(account, null);
    expect(await store.readRefresh(account), isNull);
  });

  test('quarantines corrupted profile JSON and recovers into offline mode', () async {
    final Directory dir = await Directory.systemTemp.createTemp('pt_corrupt_');
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}${Platform.pathSeparator}profile.json');
    await file.writeAsString('{corrupted json');
    final SyncProfileStore store = SyncProfileStore(
      metadata: file,
      vault: _MemoryVault(),
      environment: AppEnvironment.resolve(isReleaseBuild: true),
    );

    final SyncProfile recovered = await store.loadOrCreate();
    expect(recovered.activeAccount, isNull);
    expect(recovered.deviceId, isNotEmpty);
    final List<FileSystemEntity> backups = dir
        .listSync()
        .where((FileSystemEntity e) => e.path.contains('.corrupt.'))
        .toList();
    expect(backups, hasLength(1));
  });

  test('persists rememberPassword flag in JSON and stores password only in vault', () async {
    final Directory dir = await Directory.systemTemp.createTemp('pt_saved_pw_');
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}${Platform.pathSeparator}profile.json');
    final _MemoryVault vault = _MemoryVault();
    final SyncProfileStore store = SyncProfileStore(
      metadata: file,
      vault: vault,
      environment: AppEnvironment.resolve(isReleaseBuild: true),
    );
    final SyncProfile offline = await store.loadOrCreate();
    final Uri server = Uri.parse('https://plantree.example.com');
    final Uri otherServer = Uri.parse('https://other.example.com');

    await store.save(
      SyncProfile(
        deviceId: offline.deviceId,
        lastServer: server,
        lastUsername: 'Planner',
        rememberPassword: true,
      ),
    );
    await store.writeSavedPassword(server, 'Planner', 'SecretPass!2026');

    final SyncProfile restored = await store.loadOrCreate();
    expect(restored.rememberPassword, isTrue);
    expect(await file.readAsString(), isNot(contains('SecretPass!2026')));
    expect(await store.readSavedPassword(server, 'planner'), 'SecretPass!2026');
    expect(await store.readSavedPassword(server, ' PLANNER '), 'SecretPass!2026');
    expect(await store.readSavedPassword(otherServer, 'planner'), isNull);

    await store.writeSavedPassword(server, 'planner', null);
    expect(await store.readSavedPassword(server, 'planner'), isNull);
  });
}

class _MemoryVault implements SyncCredentialVault {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? token) async {
    if (token == null) {
      _values.remove(key);
    } else {
      _values[key] = token;
    }
  }
}
