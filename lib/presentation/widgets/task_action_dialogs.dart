import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/task_item.dart';
import 'linear_surface_button.dart';

/// Displays a flat, restrained notice for action outcomes and domain errors,
/// with an optional one-click inline action (e.g. Undo after timeline drag).
void showTaskActionFeedback(
  BuildContext context,
  String message, {
  bool isError = false,
  bool touchTarget = false,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final AppTokens tokens = context.tokens;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        elevation: 0,
        duration: duration,
        behavior: SnackBarBehavior.floating,
        width: touchTarget
            ? (MediaQuery.sizeOf(context).width - tokens.space4 * 2)
                .clamp(0, 420)
                .toDouble()
            : 420,
        backgroundColor: isError ? tokens.semanticOverdueBg : tokens.bgCanvas,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          side: BorderSide(
            color: isError ? tokens.semanticOverdue : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        content: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: isError
                          ? tokens.semanticOverdue
                          : tokens.textPrimary,
                    ),
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              SizedBox(width: tokens.space2),
              LinearSurfaceButton(
                key: const ValueKey<String>('snackbar_action_button'),
                label: actionLabel,
                compact: true,
                touchTarget: touchTarget,
                onTap: () {
                  messenger.hideCurrentSnackBar();
                  onAction();
                },
              ),
            ],
          ],
        ),
      ),
    );
}

String describeActionError(Object error) {
  if (error is DomainException) {
    return error.message;
  }
  return '操作失败：$error';
}

/// Safe deletion confirmation dialog warning explicitly when surviving direct
/// children will be detached (`parent_id = NULL`) in a single transaction.
Future<bool> showSafeDeleteTaskDialog(
  BuildContext context, {
  required TaskItem task,
  required int directLiveChildrenCount,
}) async {
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppTokens tokens = dialogContext.tokens;
      final TextTheme textTheme = Theme.of(dialogContext).textTheme;

      return Dialog(
        backgroundColor: tokens.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: EdgeInsets.all(tokens.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('确认删除任务', style: textTheme.titleLarge),
                SizedBox(height: tokens.space3),
                Text('将软删除「${task.title}」。', style: textTheme.bodyMedium),
                if (directLiveChildrenCount > 0) ...<Widget>[
                  SizedBox(height: tokens.space3),
                  Container(
                    padding: EdgeInsets.all(tokens.space3),
                    decoration: BoxDecoration(
                      color: tokens.semanticOverdueBg,
                      borderRadius: BorderRadius.circular(tokens.radiusMd),
                      border: Border.all(
                        color: tokens.semanticOverdue,
                        width: tokens.borderWidth,
                      ),
                    ),
                    child: Text(
                      '该任务下挂载了 $directLiveChildrenCount 个存活子任务。'
                      '删除后将在同一事务中解除这些子任务的父级挂载（子任务本身及其下级关系保留）。',
                      style: AppTheme.tabular(
                        textTheme.bodySmall!.copyWith(
                          color: tokens.semanticOverdue,
                        ),
                      ),
                    ),
                  ),
                ],
                SizedBox(height: tokens.space4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    LinearSurfaceButton(
                      key: const ValueKey<String>('cancel_delete_button'),
                      label: '取消',
                      onTap: () => Navigator.of(dialogContext).pop(false),
                    ),
                    SizedBox(width: tokens.space2),
                    LinearSurfaceButton(
                      key: const ValueKey<String>('confirm_delete_button'),
                      label: '确认删除',
                      isDanger: true,
                      onTap: () => Navigator.of(dialogContext).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}
