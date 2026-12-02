import 'package:material_ui/material_ui.dart';

import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_sync_dialog_frame.dart';

enum AccountLogoutAction { export, disconnect }

Future<AccountLogoutAction?> showAccountLogoutDialog(BuildContext context) =>
    showDialog<AccountLogoutAction>(
      context: context,
      builder: (BuildContext context) => AccountSyncDialogFrame(
        title: '切回离线模式',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            label: '导出后退出',
            onTap: () => Navigator.of(context).pop(AccountLogoutAction.export),
          ),
          LinearSurfaceButton(
            label: '退出账号',
            isPrimary: true,
            onTap: () =>
                Navigator.of(context).pop(AccountLogoutAction.disconnect),
          ),
        ],
        children: const <Widget>[
          Text('当前账号的本机缓存和待上传修改会保留。下次登录同一账号可继续同步。'),
          Text('如需单独保留这份任务清单，可先导出 JSON 备份。'),
        ],
      ),
    );

Future<OfflineImportChoice?> showAccountImportDialog(BuildContext context) =>
    showDialog<OfflineImportChoice>(
      context: context,
      builder: (BuildContext context) => AccountSyncDialogFrame(
        title: '切换到在线模式',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            label: '仅使用账号数据',
            onTap: () =>
                Navigator.of(context).pop(OfflineImportChoice.accountOnly),
          ),
          LinearSurfaceButton(
            label: '合并上传',
            isPrimary: true,
            onTap: () => Navigator.of(context).pop(OfflineImportChoice.merge),
          ),
        ],
        children: const <Widget>[
          Text('合并上传会先备份本机的离线任务，再把它们导入此账号。'),
          Text('仅使用账号数据会从服务器同步任务，并保留原离线任务清单。'),
        ],
      ),
    );
