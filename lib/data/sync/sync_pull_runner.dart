import '../../domain/repositories/sync_backend.dart';

/// Shared Pull cursor and epoch handling for active sync and offline import.
class SyncPullRunner {
  const SyncPullRunner({
    required this.local,
    required this.remote,
    this.isCancelled,
    this.onTaskColorSupport,
  });

  final LocalSyncBackend local;
  final SyncRemote remote;
  final bool Function()? isCancelled;
  final void Function(bool)? onTaskColorSupport;

  bool get _cancelled => isCancelled?.call() ?? false;

  Future<String?> pull() async {
    SyncPosition position = await local.position();
    while (!_cancelled) {
      final SyncPullPage page;
      try {
        final SyncJson body = await remote.pull(
          position.epoch,
          position.sequence,
        );
        if (_cancelled) return null;
        page = SyncPullPage.read(body, position);
      } on SyncRemoteException catch (error) {
        if (error.code != 'sync_reset_required') rethrow;
        return recoverBaseline();
      }
      if (position.epoch != null && position.epoch != page.epoch) {
        return recoverBaseline();
      }
      onTaskColorSupport?.call(page.taskColorsSupported);
      await local.applyPull(page.body);
      if (!page.hasMore) return page.epoch;
      position = SyncPosition(page.epoch, page.sequence);
    }
    return null;
  }

  Future<String?> recoverBaseline() async {
    SyncPosition position = const SyncPosition(null, 0);
    final List<SyncJson> commits = <SyncJson>[];
    while (!_cancelled) {
      final SyncJson body = await remote.pull(
        position.epoch,
        position.sequence,
      );
      if (_cancelled) return null;
      final SyncPullPage page = SyncPullPage.read(body, position);
      if (position.epoch != null && position.epoch != page.epoch) {
        throw const FormatException('同步基准在重拉期间发生变化');
      }
      commits.addAll(page.commits);
      if (!page.hasMore) {
        onTaskColorSupport?.call(page.taskColorsSupported);
        await local.replaceBaseline(
          page.epoch,
          commits,
          page.sequence,
          taskColorsSupported: page.taskColorsSupported,
        );
        return page.epoch;
      }
      position = SyncPosition(page.epoch, page.sequence);
    }
    return null;
  }
}

class SyncPullPage {
  const SyncPullPage(
    this.body,
    this.epoch,
    this.sequence,
    this.hasMore,
    this.commits,
  );

  factory SyncPullPage.read(SyncJson body, SyncPosition previous) {
    final Object? sequence = body['next_seq'];
    final Object? epoch = body['epoch'];
    final Object? more = body['has_more'];
    final Object? commits = body['commits'];
    if (sequence is! int ||
        epoch is! String ||
        epoch.isEmpty ||
        more is! bool ||
        sequence < previous.sequence ||
        (more && sequence == previous.sequence) ||
        commits is! List<Object?> ||
        commits.any((Object? value) => value is! SyncJson)) {
      throw const FormatException('服务端返回了无效的同步游标');
    }
    return SyncPullPage(body, epoch, sequence, more, commits.cast<SyncJson>());
  }

  final SyncJson body;
  final String epoch;
  final int sequence;
  final bool hasMore;
  final List<SyncJson> commits;

  bool get taskColorsSupported => body['task_colors'] == true;
}
