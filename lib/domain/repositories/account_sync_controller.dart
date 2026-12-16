import '../models/sync_profile.dart';
import '../models/sync_session.dart';
import '../services/sync_engine.dart';

enum OfflineImportChoice { accountOnly, merge }

enum AccountPasswordChange {
  requiresSignIn,
  signedOut,
  signedOutWithCredentialWarning,
}

class AccountSyncState {
  const AccountSyncState({
    this.account,
    this.sync = const SyncStatus(phase: SyncPhase.offline),
    this.changing = false,
    this.passwordChange,
    this.taskColorsSupported,
    this.planningActive = false,
  });

  final SyncAccount? account;
  final SyncStatus sync;
  final bool changing;
  final AccountPasswordChange? passwordChange;
  final bool? taskColorsSupported;
  final bool planningActive;

  bool get taskColorsAvailable =>
      account == null || taskColorsSupported == true;
}

class SyncConflictItem {
  const SyncConflictItem({
    required this.id,
    required this.taskId,
    required this.field,
    required this.localValue,
    required this.remoteValue,
    required this.createdAt,
  });

  final String id;
  final String? taskId;
  final String field;
  final String? localValue;
  final String? remoteValue;
  final int createdAt;
}

abstract interface class AccountSyncController {
  AccountSyncState get state;

  Stream<AccountSyncState> get changes;

  Uri? get defaultServer;

  String? get savedUsername;

  bool get savedAllowInsecureHttp;

  bool get savedRememberPassword;

  Future<String?> loadSavedPassword({
    required Uri server,
    required String identifier,
    bool allowInsecureHttp = false,
  });

  Future<int> offlineTaskCount();

  Future<SyncServerHealth> checkServer(
    Uri server, {
    bool allowInsecureHttp = false,
  });

  Future<void> sendEmailCode({
    required Uri server,
    required String email,
    required String purpose,
    bool allowInsecureHttp = false,
  });

  Future<void> sendBindEmailCode(String email);

  Future<void> bindEmail({
    required String email,
    required String code,
    required String currentPassword,
  });

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> resetPasswordByEmail({
    required Uri server,
    required String email,
    required String code,
    required String newPassword,
    bool allowInsecureHttp = false,
  });

  Future<void> connect({
    required Uri server,
    required String username,
    required String password,
    required bool register,
    required OfflineImportChoice importChoice,
    bool allowInsecureHttp = false,
    bool rememberPassword = false,
    String? email,
    String? emailCode,
  });

  Future<void> disconnect();

  Future<void> syncNow();

  Future<List<SyncConflictItem>> conflicts();

  Future<void> resolveConflict(String id, {required bool restore});
}
