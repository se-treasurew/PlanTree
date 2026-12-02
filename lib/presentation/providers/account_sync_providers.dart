import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/account_sync_controller.dart';

/// Assigned by the composition root on platforms with account support.
final accountSyncControllerProvider = Provider<AccountSyncController?>(
  (Ref ref) => null,
);

final accountSyncStateProvider = StreamProvider.autoDispose<AccountSyncState>((
  Ref ref,
) {
  final AccountSyncController? controller = ref.watch(
    accountSyncControllerProvider,
  );
  if (controller == null) return const Stream<AccountSyncState>.empty();
  return Stream<AccountSyncState>.multi((
    MultiStreamController<AccountSyncState> stream,
  ) {
    final StreamSubscription<AccountSyncState> subscription = controller.changes
        .listen(stream.add, onError: stream.addError, onDone: stream.close);
    stream.onCancel = subscription.cancel;
    stream.add(controller.state);
  });
});

final accountSyncConflictsProvider =
    FutureProvider.autoDispose<List<SyncConflictItem>>((Ref ref) async {
      final AccountSyncController? controller = ref.watch(
        accountSyncControllerProvider,
      );
      final AccountSyncState? state = ref.watch(accountSyncStateProvider).value;
      if (controller == null ||
          state == null ||
          state.account == null ||
          state.changing) {
        return const <SyncConflictItem>[];
      }
      return controller.conflicts();
    });
