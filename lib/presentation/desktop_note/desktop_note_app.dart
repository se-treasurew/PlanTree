import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_view.dart';

/// Root Flutter application hosted inside the secondary Win32
/// `DesktopNoteWindow` (`desktopNoteMain` Dart entrypoint).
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
    _clientChannel.setMethodCallHandler(null);
    super.dispose();
  }

  void _notifyReadyOnce() {
    if (_readySent) {
      return;
    }
    _readySent = true;
    unawaited(
      _clientChannel.invokeMethod<bool>('ready').catchError((_) => false),
    );
  }

  Future<Object?> _handleHostCall(MethodCall call) async {
    if (call.method == 'onSnapshotUpdated' &&
        call.arguments is Map<Object?, Object?>) {
      final DesktopNoteSnapshot next = DesktopNoteSnapshot.fromMap(
        call.arguments as Map<Object?, Object?>,
      );
      if (mounted) {
        setState(() => _snapshot = next);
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
    unawaited(
      _clientChannel
          .invokeMethod<bool>('dispatchAction', payload)
          .catchError((_) => false),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlanTree 今日便笺',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.crispLight(),
      home: Scaffold(
        body: DesktopNoteView(
          snapshot: _snapshot,
          onStartDrag: _startDrag,
          onQuickAdd: (String title) => _dispatchAction(<String, Object?>{
            'action': 'quickAdd',
            'title': title,
          }),
          onToggleDone: (DesktopNoteTaskEntry task) =>
              _dispatchAction(<String, Object?>{
            'action': 'toggleDone',
            'taskId': task.id,
            'currentlyDone': task.isDone,
          }),
          onDeferTomorrow: (String taskId) =>
              _dispatchAction(<String, Object?>{
            'action': 'deferTomorrow',
            'taskId': taskId,
          }),
          onCancelTask: (String taskId) => _dispatchAction(<String, Object?>{
            'action': 'cancelTask',
            'taskId': taskId,
          }),
          onDeleteTask: (String taskId) => _dispatchAction(<String, Object?>{
            'action': 'deleteTask',
            'taskId': taskId,
          }),
          onToggleAlwaysOnTop: () => _dispatchAction(<String, Object?>{
            'action': 'toggleAlwaysOnTop',
          }),
          onToggleLocked: () => _dispatchAction(<String, Object?>{
            'action': 'toggleLocked',
          }),
          onCycleOpacity: () => _dispatchAction(<String, Object?>{
            'action': 'cycleOpacity',
          }),
          onOpenMainPanel: ({bool jumpToDay = false}) =>
              _dispatchAction(<String, Object?>{
            'action': 'openMainPanel',
            'jumpToDay': jumpToDay,
          }),
          onCloseNote: () => _dispatchAction(<String, Object?>{
            'action': 'closeNote',
          }),
        ),
      ),
    );
  }
}
