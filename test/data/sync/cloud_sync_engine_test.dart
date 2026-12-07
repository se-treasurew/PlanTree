import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/sync/cloud_sync_engine.dart';
import 'package:plantree/data/sync/noop_sync_engine.dart';
import 'package:plantree/data/sync/sync_pull_runner.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/services/sync_engine.dart';

void main() {
  test(
    'Pull keeps the previous baseline when its epoch changes mid-recovery',
    () async {
      final _Local local = _Local()..cursor = const SyncPosition('old', 3);
      final _Remote remote = _Remote(
        onPush: (_) async => throw StateError('unexpected push'),
        onPull: (String? epoch, int since) async {
          if (epoch == 'old') {
            throw const SyncRemoteException('sync_reset_required');
          }
          if (since == 0) return _page('restored', 1, more: true);
          return _page('changed-again', 2);
        },
      );
      final SyncPullRunner runner = SyncPullRunner(
        local: local,
        remote: remote,
      );
      await expectLater(runner.pull(), throwsFormatException);
      expect(local.cursor.epoch, 'old');
      expect(local.cursor.sequence, 3);
      expect(local.baseline, isEmpty);
    },
  );

  test('Pull discards a response when cancelled before applying it', () async {
    final _Local local = _Local();
    bool cancelled = false;
    final _Remote remote = _Remote(
      onPush: (_) async => throw StateError('unexpected push'),
      onPull: (_, _) async {
        cancelled = true;
        return _page('epoch', 1);
      },
    );
    final SyncPullRunner runner = SyncPullRunner(
      local: local,
      remote: remote,
      isCancelled: () => cancelled,
    );
    expect(await runner.pull(), isNull);
    expect(local.cursor.sequence, 0);
  });

  test('offline engine has no active work', () async {
    const NoopSyncEngine engine = NoopSyncEngine();
    engine.start();
    await engine.synchronize();
    expect(engine.currentStatus.phase, SyncPhase.offline);
    expect(engine.status, emitsDone);
    await engine.close();
  });

  test(
    'retry uses the same batch and Push hints do not advance Pull',
    () async {
      final _Local local = _Local()..pending = true;
      final List<SyncJson> sent = <SyncJson>[];
      final List<int> since = <int>[];
      final _Remote remote = _Remote(
        onPush: (SyncJson request) async {
          sent.add(request);
          if (sent.length == 1) {
            throw const SyncRemoteException('network_error');
          }
          return <String, Object?>{'latest_seq': 100};
        },
        onPull: (String? epoch, int start) async {
          since.add(start);
          return _page('server-epoch', start);
        },
      );
      final CloudSyncEngine engine = CloudSyncEngine(
        local: local,
        remote: remote,
        deviceId: 'device',
      );
      addTearDown(engine.close);

      await engine.synchronize();
      expect(engine.currentStatus.phase, SyncPhase.offline);
      expect(local.pending, isTrue);

      await engine.synchronize();
      expect(sent, hasLength(2));
      expect(identical(sent.first, sent.last), isTrue);
      expect(since, everyElement(0));
      expect(local.pending, isFalse);
      expect(engine.currentStatus.phase, SyncPhase.synced);
    },
  );

  test(
    'old epoch fetches all baseline pages before replacing local state',
    () async {
      final _Local local = _Local()
        ..cursor = const SyncPosition('old', 12)
        ..pending = true;
      final List<(String?, int)> requests = <(String?, int)>[];
      final _Remote remote = _Remote(
        onPull: (String? epoch, int start) async {
          requests.add((epoch, start));
          if (epoch == 'old') {
            throw const SyncRemoteException('sync_reset_required');
          }
          if (start == 0) {
            return _page(
              'new',
              1,
              more: true,
              commits: <SyncJson>[
                <String, Object?>{'seq': 1},
              ],
            );
          }
          if (start == 1) {
            return _page(
              'new',
              2,
              commits: <SyncJson>[
                <String, Object?>{'seq': 2},
              ],
            );
          }
          return _page('new', 2);
        },
        onPush: (SyncJson request) async {
          expect(request['epoch'], 'new');
          expect(local.baseline.map((SyncJson c) => c['seq']), <int>[1, 2]);
          return <String, Object?>{'latest_seq': 2};
        },
      );
      final CloudSyncEngine engine = CloudSyncEngine(
        local: local,
        remote: remote,
        deviceId: 'device',
      );
      addTearDown(engine.close);

      await engine.synchronize();
      expect(requests, <(String?, int)>[
        ('old', 12),
        (null, 0),
        ('new', 1),
        ('new', 2),
      ]);
      expect(local.cursor.sequence, 2);
      expect(local.pending, isFalse);
      expect(engine.currentStatus.phase, SyncPhase.synced);
    },
  );
}

SyncJson _page(
  String epoch,
  int cursor, {
  bool more = false,
  List<SyncJson> commits = const <SyncJson>[],
}) => <String, Object?>{
  'epoch': epoch,
  'next_seq': cursor,
  'has_more': more,
  'commits': commits,
};

class _Remote implements SyncRemote {
  _Remote({required this.onPush, required this.onPull});

  final Future<SyncJson> Function(SyncJson) onPush;
  final Future<SyncJson> Function(String?, int) onPull;

  @override
  void dispose() {}

  @override
  Future<SyncJson> push(SyncJson request) => onPush(request);

  @override
  Future<SyncJson> pull(String? epoch, int since, {int limit = 100}) =>
      onPull(epoch, since);

  @override
  Stream<int> subscribe() => const Stream<int>.empty();
}

class _Local implements LocalSyncBackend {
  SyncPosition cursor = const SyncPosition(null, 0);
  bool pending = false;
  SyncJson? batch;
  List<SyncJson> baseline = <SyncJson>[];

  @override
  Future<void> acknowledge(SyncJson request, SyncJson response) async {
    expect(request, same(batch));
    pending = false;
    batch = null;
  }

  @override
  Future<void> applyPull(SyncJson page) async {
    cursor = SyncPosition(page['epoch'] as String, page['next_seq'] as int);
  }

  @override
  Future<int> pendingCount() async => pending ? 1 : 0;

  @override
  Future<SyncPosition> position() async => cursor;

  @override
  Future<SyncJson?> preparePush(
    String epoch,
    String deviceId, {
    bool taskColorsSupported = true,
  }) async {
    if (!pending) return null;
    return batch ??= <String, Object?>{
      'batch_id': 'first',
      'epoch': epoch,
      'device_id': deviceId,
    };
  }

  @override
  Future<void> rejectPush(SyncJson request, String reason) async {
    pending = false;
  }

  @override
  Future<void> replaceBaseline(
    String epoch,
    List<SyncJson> commits,
    int nextSeq, {
    bool taskColorsSupported = true,
  }) async {
    cursor = SyncPosition(epoch, nextSeq);
    baseline = commits;
    batch = null;
  }

  @override
  Stream<void> watchChanges() => const Stream<void>.empty();
}
