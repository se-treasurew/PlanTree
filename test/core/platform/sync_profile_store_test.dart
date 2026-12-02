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
      server: Uri.parse('https://plan.example.invalid'),
      userId: 'user',
      username: 'planner',
    );
    await store.writeRefresh(account, 'synthetic-refresh-credential');
    await store.save(
      SyncProfile(
        deviceId: offline.deviceId,
        activeAccount: account,
        lastServer: account.server,
      ),
    );
    final SyncProfile restored = await store.loadOrCreate();
    expect(restored.deviceId, offline.deviceId);
    expect(restored.activeAccount?.userId, account.userId);
    expect(restored.lastServer, account.server);
    expect(restored.activeAccount?.server, account.server);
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
