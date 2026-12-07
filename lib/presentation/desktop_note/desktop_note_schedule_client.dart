import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../domain/models/desktop_note_snapshot.dart';

/// Keeps one in-flight scheduling action scoped to the visible note workspace.
class DesktopNoteScheduleClient {
  DesktopNoteScheduleClient({required this.send, required this.onError});

  final Future<bool?> Function(Map<String, Object?>) send;
  final void Function(String) onError;

  String _scopeId = '';
  String? _requestId;
  String? _answeredConfirmation;
  Completer<bool>? _result;
  Timer? _responseTimeout;

  DesktopNoteScheduleOverlap? overlap;

  Future<bool> start(Map<String, Object?> payload) {
    if (_scopeId.isEmpty || _result != null) return Future<bool>.value(false);
    final Completer<bool> result = Completer<bool>();
    _result = result;
    _requestId = const Uuid().v7();
    _dispatch(payload);
    return result.future;
  }

  void onSnapshot(DesktopNoteSnapshot snapshot) {
    if (snapshot.scheduleScopeId != _scopeId) {
      _finish(false);
      _scopeId = snapshot.scheduleScopeId;
    }
    final DesktopNoteScheduleFeedback? feedback = snapshot.scheduleFeedback;
    if (feedback == null || feedback.requestId != _requestId) return;
    final DesktopNoteScheduleOverlap? nextOverlap = feedback.overlap;
    if (nextOverlap != null &&
        nextOverlap.confirmationId == _answeredConfirmation) {
      return;
    }
    _responseTimeout?.cancel();
    overlap = nextOverlap;
    if (nextOverlap == null) {
      _finish(feedback.saved, error: feedback.errorMessage);
    }
  }

  void answer(bool confirmed) {
    final DesktopNoteScheduleOverlap? current = overlap;
    if (current == null) return;
    overlap = null;
    _answeredConfirmation = current.confirmationId;
    _dispatch(<String, Object?>{
      'action': 'answerSchedule',
      'confirmationId': current.confirmationId,
      'confirmed': confirmed,
    });
  }

  void _dispatch(Map<String, Object?> payload) {
    final String? requestId = _requestId;
    _responseTimeout?.cancel();
    _responseTimeout = Timer(const Duration(seconds: 15), () {
      _finish(false, error: '未收到排期结果，请核对时间轴后重试。');
    });
    unawaited(() async {
      try {
        final bool? delivered = await send(<String, Object?>{
          ...payload,
          'scheduleScopeId': _scopeId,
          'requestId': requestId,
        });
        if (delivered == true) return;
      } on Object {
        // The note host may have exited before receiving this action.
      }
      if (_requestId == requestId) {
        _finish(false, error: '无法与主面板通信，请重试。');
      }
    }());
  }

  void _finish(bool saved, {String? error}) {
    _responseTimeout?.cancel();
    _responseTimeout = null;
    _result?.complete(saved);
    _result = null;
    _requestId = null;
    _answeredConfirmation = null;
    overlap = null;
    if (error != null) onError(error);
  }

  void dispose() => _finish(false);
}
