import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../widgets/task_action_dialogs.dart';
import 'desktop_note_schedule_client.dart';
import 'desktop_note_schedule_overlay.dart';
import 'desktop_note_view.dart';

/// Root Flutter application hosted inside the isolated `--desktop-note` Win32
/// child process (`desktopNoteMain` Dart entrypoint).
class DesktopNoteApp extends StatefulWidget {
  const DesktopNoteApp({super.key});

  @override
  State<DesktopNoteApp> createState() => _DesktopNoteAppState();
}

class _DesktopNoteAppState extends State<DesktopNoteApp> {
  static const MethodChannel _clientChannel = MethodChannel(
    'com.plantree.app/desktop_note_client',
  );

  DesktopNoteSnapshot _snapshot = DesktopNoteSnapshot.empty;
  final GlobalKey _noteScaffold = GlobalKey();
  late final DesktopNoteScheduleClient _schedule = DesktopNoteScheduleClient(
    send: _sendAction,
    onError: (String error) {
      final BuildContext? context = _noteScaffold.currentContext;
      if (context != null) {
        showTaskActionFeedback(
          context,
          error,
          isError: true,
          touchTarget: true,
        );
      }
    },
  );
  bool _readySent = false;

  @override
  void initState() {
    super.initState();
    _clientChannel.setMethodCallHandler(_handleHostCall);
    WidgetsBinding.instance.addPostFrameCallback((_) => _notifyReadyOnce());
    Timer(const Duration(milliseconds: 50), _notifyReadyOnce);
  }

  @override
  void dispose() {
    _schedule.dispose();
    _clientChannel.setMethodCallHandler(null);
    super.dispose();
  }

  void _notifyReadyOnce() {
    if (_readySent) return;
    _readySent = true;
    unawaited(
      _clientChannel.invokeMethod<bool>('ready').catchError((_) => false),
    );
  }

  Future<Object?> _handleHostCall(MethodCall call) async {
    if (call.method == 'onSnapshotJson' && call.arguments is String) {
      try {
        final Object? decoded = jsonDecode(call.arguments as String);
        if (decoded is Map<Object?, Object?>) {
          final DesktopNoteSnapshot next = DesktopNoteSnapshot.fromMap(decoded);
          if (mounted) {
            setState(() {
              _snapshot = next;
              _schedule.onSnapshot(next);
            });
          }
        }
      } catch (_) {
        // Ignore malformed IPC payloads safely.
      }
    }
    return null;
  }

  void _startDrag() {
    unawaited(
      _clientChannel.invokeMethod<bool>('startDrag').catchError((_) => false),
    );
  }

  void _dispatchAction(Map<String, Object?> payload) {
    unawaited(_sendAction(payload).catchError((_) => false));
  }

  Future<bool?> _sendAction(Map<String, Object?> payload) => _clientChannel
      .invokeMethod<bool>('dispatchActionJson', jsonEncode(payload));

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlanTree 今日便笺',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.crispLight(),
      home: Scaffold(
        key: _noteScaffold,
        body: DesktopNoteScheduleOverlay(
          overlap: _schedule.overlap,
          onDecision: (bool confirmed) =>
              setState(() => _schedule.answer(confirmed)),
          child: DesktopNoteView(
            snapshot: _snapshot,
            onStartDrag: _startDrag,
            onShiftDate: (int deltaDays) => _dispatchAction(<String, Object?>{
              'action': 'shiftDate',
              'deltaDays': deltaDays,
            }),
            onGoToday: () =>
                _dispatchAction(const <String, Object?>{'action': 'goToday'}),
            onSelectViewMode: (DesktopNoteViewMode mode) =>
                _dispatchAction(<String, Object?>{
                  'action': 'setViewMode',
                  'mode': mode.wireValue,
                }),
            onQuickAdd: (String title) => _dispatchAction(<String, Object?>{
              'action': 'quickAdd',
              'title': title,
            }),
            onCreateScheduledTask: (String title, int start, int end) =>
                _schedule.start(<String, Object?>{
                  'action': 'createScheduledTask',
                  'title': title,
                  'periodKey': _snapshot.effectiveDateKey,
                  'startMinute': start,
                  'endMinute': end,
                }),
            onScheduleTask: (String taskId, int start, int end) => unawaited(
              _schedule.start(<String, Object?>{
                'action': 'scheduleTask',
                'taskId': taskId,
                'startMinute': start,
                'endMinute': end,
              }),
            ),
            onUnscheduleTask: (String taskId) => _dispatchAction(
              <String, Object?>{'action': 'unscheduleTask', 'taskId': taskId},
            ),
            onToggleDone: (DesktopNoteTaskEntry task) =>
                _dispatchAction(<String, Object?>{
                  'action': 'toggleDone',
                  'taskId': task.id,
                  'currentlyDone': task.isDone,
                }),
            onDeferTomorrow: (String taskId) => unawaited(
              _schedule.start(<String, Object?>{
                'action': 'deferTomorrow',
                'taskId': taskId,
              }),
            ),
            onCancelTask: (String taskId) => _dispatchAction(<String, Object?>{
              'action': 'cancelTask',
              'taskId': taskId,
            }),
            onDeleteTask: (String taskId) => _dispatchAction(<String, Object?>{
              'action': 'deleteTask',
              'taskId': taskId,
            }),
            onToggleAlwaysOnTop: () => _dispatchAction(const <String, Object?>{
              'action': 'toggleAlwaysOnTop',
            }),
            onToggleLocked: () => _dispatchAction(const <String, Object?>{
              'action': 'toggleLocked',
            }),
            onCycleOpacity: () => _dispatchAction(const <String, Object?>{
              'action': 'cycleOpacity',
            }),
            onOpenMainPanel:
                ({bool jumpToDay = false, bool openToday = false}) =>
                    _dispatchAction(<String, Object?>{
                      'action': 'openMainPanel',
                      'jumpToDay': jumpToDay,
                      'openToday': openToday,
                    }),
            onCloseNote: () =>
                _dispatchAction(const <String, Object?>{'action': 'closeNote'}),
          ),
        ),
      ),
    );
  }
}
