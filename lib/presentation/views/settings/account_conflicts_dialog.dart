import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';

class AccountConflictsDialog extends StatefulWidget {
  const AccountConflictsDialog({super.key, required this.controller});

  final AccountSyncController controller;

  @override
  State<AccountConflictsDialog> createState() => _AccountConflictsDialogState();
}

class _AccountConflictsDialogState extends State<AccountConflictsDialog> {
  late Future<List<SyncConflictItem>> _items = widget.controller.conflicts();
  bool _busy = false;
  String? _feedback;

  Future<void> _resolve(SyncConflictItem item, {required bool restore}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      await widget.controller.resolveConflict(item.id, restore: restore);
      if (!mounted) return;
      setState(() => _items = widget.controller.conflicts());
    } catch (error) {
      if (mounted) setState(() => _feedback = accountSyncErrorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) setState(() => _feedback = '已复制副本。');
    } catch (_) {
      if (mounted) setState(() => _feedback = '复制失败，请尝试选中文字。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return AccountSyncDialogFrame(
      title: '同步冲突',
      actions: <Widget>[
        LinearSurfaceButton(
          label: '关闭',
          onTap: _busy ? null : () => Navigator.of(context).pop(),
        ),
      ],
      children: <Widget>[
        if (_feedback != null)
          Semantics(liveRegion: true, child: Text(_feedback!)),
        FutureBuilder<List<SyncConflictItem>>(
          future: _items,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<SyncConflictItem>> snapshot,
              ) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Text('正在读取冲突副本…');
                }
                final List<SyncConflictItem>? items = snapshot.data;
                if (items == null) return const Text('无法读取冲突副本，请稍后重试。');
                if (items.isEmpty) return const Text('暂无待处理的同步冲突。');
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                  ),
                  child: ListView.separated(
                    primary: false,
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => SizedBox(height: tokens.space3),
                    itemBuilder: (_, int index) {
                      final SyncConflictItem item = items[index];
                      return _ConflictRow(
                        key: ValueKey<String>(item.id),
                        item: item,
                        onCopy: item.localValue == null
                            ? null
                            : () => unawaited(_copy(item.localValue!)),
                        onRestore: _busy
                            ? null
                            : () => unawaited(_resolve(item, restore: true)),
                        onDismiss: _busy
                            ? null
                            : () => unawaited(_resolve(item, restore: false)),
                      );
                    },
                  ),
                );
              },
        ),
      ],
    );
  }
}

class _ConflictRow extends StatelessWidget {
  const _ConflictRow({
    super.key,
    required this.item,
    this.onCopy,
    this.onRestore,
    this.onDismiss,
  });

  final SyncConflictItem item;
  final VoidCallback? onCopy;
  final VoidCallback? onRestore;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? restoreLabel = switch (item.field) {
      'title' || 'note' => '恢复副本',
      'offline_import_task' => '存为新任务',
      _ => null,
    };
    final String label = switch (item.field) {
      'title' => '标题冲突',
      'note' => '备注冲突',
      'offline_import_task' => '导入遇到同一个任务',
      'rejected_task' => '任务修改未上传',
      'rejected_preferences' => '偏好修改未上传',
      _ => '同步副本',
    };
    return Container(
      padding: EdgeInsets.all(tokens.space3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.space2,
        children: <Widget>[
          Text(label, style: textTheme.titleSmall),
          if (item.field == 'rejected_task' ||
              item.field == 'rejected_preferences')
            Text('可复制这份修改，检查后重新编辑。', style: textTheme.labelSmall),
          if (restoreLabel != null && item.remoteValue != null) ...<Widget>[
            Text('服务器采用的内容', style: textTheme.labelSmall),
            SelectableText(
              _preview(item.remoteValue!),
              style: textTheme.bodySmall,
            ),
          ],
          Text('保留的副本', style: textTheme.labelSmall),
          SelectableText(
            _preview(item.localValue ?? '空内容'),
            style: textTheme.bodySmall,
          ),
          Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              if (onCopy != null)
                LinearSurfaceButton(
                  label: '复制副本',
                  onTap: onCopy,
                  compact: true,
                ),
              if (restoreLabel != null)
                LinearSurfaceButton(
                  label: restoreLabel,
                  onTap: onRestore,
                  compact: true,
                ),
              LinearSurfaceButton(
                label: '标记已处理',
                onTap: onDismiss,
                compact: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _preview(String value) {
  const int size = 1600;
  if (value.length <= size) return value;
  final int finalUnit = value.codeUnitAt(size - 1);
  final int end = finalUnit >= 0xd800 && finalUnit <= 0xdbff ? size - 1 : size;
  return '${value.substring(0, end)}…';
}
