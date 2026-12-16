import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/domain_exception.dart';
import '../../widgets/linear_surface_button.dart';

class PlanningDialog extends StatelessWidget {
  const PlanningDialog({super.key, required this.child, this.scroll = true});
  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Dialog(
      elevation: 0,
      insetPadding: EdgeInsets.all(t.space3),
      backgroundColor: t.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusLg),
        side: BorderSide(color: t.borderSubtle, width: t.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: scroll
            ? SingleChildScrollView(
                padding: EdgeInsets.all(t.space4),
                child: child,
              )
            : child,
      ),
    );
  }
}

Future<void> showPlanningSheet(
  BuildContext context,
  Listenable listenable,
  Widget Function() content,
) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: t.bgSurface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusLg)),
    ),
    clipBehavior: Clip.hardEdge,
    builder: (_) => FractionallySizedBox(
      heightFactor: .82,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: listenable,
          builder: (_, _) => content(),
        ),
      ),
    ),
  );
}

Future<bool> confirmPlanningAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  bool danger = false,
}) async {
  final t = context.tokens;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialog) => PlanningDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          SizedBox(height: t.space3),
          Text(message),
          SizedBox(height: t.space4),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: t.space2,
            runSpacing: t.space2,
            children: [
              LinearSurfaceButton(
                label: '取消',
                onTap: () => Navigator.pop(dialog, false),
              ),
              LinearSurfaceButton(
                label: confirm,
                isPrimary: !danger,
                isDanger: danger,
                onTap: () => Navigator.pop(dialog, true),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return result ?? false;
}

void planningMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(elevation: 0, content: Text(message)));
}

class PlanningSaveButtons extends StatelessWidget {
  const PlanningSaveButtons({
    super.key,
    required this.busy,
    required this.editing,
    required this.save,
  });
  final bool busy;
  final bool editing;
  final VoidCallback? save;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: t.space2,
      runSpacing: t.space1,
      children: [
        LinearSurfaceButton(label: '取消', onTap: () => Navigator.pop(context)),
        LinearSurfaceButton(
          label: busy
              ? '保存中'
              : !editing
              ? '创建'
              : '保存',
          isPrimary: true,
          onTap: busy ? null : save,
        ),
      ],
    );
  }
}

String planningError(Object e) =>
    e is DomainException ? e.message : '操作未完成，请检查本机存储和文件权限。';
