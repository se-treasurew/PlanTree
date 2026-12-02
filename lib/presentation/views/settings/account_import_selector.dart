import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/repositories/account_sync_controller.dart';

/// Explicit opt-in consent shown when the user enters a non-loopback HTTP URL.
class InsecureHttpConsentBox extends StatelessWidget {
  const InsecureHttpConsentBox({
    super.key,
    required this.accepted,
    required this.enabled,
    required this.onChanged,
  });

  final bool accepted;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.all(tokens.space2),
      decoration: BoxDecoration(
        color: tokens.semanticOverdueBg,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.semanticOverdue,
          width: tokens.borderWidth,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              key: const ValueKey<String>('account_sync_allow_http'),
              value: accepted,
              onChanged: enabled
                  ? (bool? next) => onChanged(next ?? false)
                  : null,
            ),
          ),
          SizedBox(width: tokens.space2),
          Expanded(
            child: GestureDetector(
              onTap: enabled ? () => onChanged(!accepted) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '我了解明文 HTTP 存在传输风险，仍要连接此服务器',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.semanticOverdue,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: tokens.space1),
                  Text(
                    '密码和任务数据将不经过 HTTPS 加密，仅建议在内网或受信任自建环境使用。',
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline selector for how existing offline tasks should be handled when
/// switching from offline mode to an online sync account.
class AccountImportSelector extends StatelessWidget {
  const AccountImportSelector({
    super.key,
    required this.offlineTaskCount,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final int offlineTaskCount;
  final OfflineImportChoice value;
  final bool enabled;
  final ValueChanged<OfflineImportChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space2,
      children: <Widget>[
        Text(
          '本机离线任务处理（共 $offlineTaskCount 条）',
          style: textTheme.labelMedium?.copyWith(color: tokens.textSecondary),
        ),
        _ImportOptionTile(
          key: const ValueKey<String>('account_import_merge'),
          title: '合并上传本机离线任务（推荐）',
          subtitle: '先自动留存备份，再将本机离线任务导入此账号并同步到服务器。',
          selected: value == OfflineImportChoice.merge,
          enabled: enabled,
          onTap: () => onChanged(OfflineImportChoice.merge),
        ),
        _ImportOptionTile(
          key: const ValueKey<String>('account_import_account_only'),
          title: '仅使用服务器账号数据',
          subtitle: '保留原离线任务清单不动，仅拉取并同步服务器上的任务。',
          selected: value == OfflineImportChoice.accountOnly,
          enabled: enabled,
          onTap: () => onChanged(OfflineImportChoice.accountOnly),
        ),
      ],
    );
  }
}

class _ImportOptionTile extends StatelessWidget {
  const _ImportOptionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: EdgeInsets.all(tokens.space3),
        decoration: BoxDecoration(
          color: selected ? tokens.bgSelected : tokens.bgCanvas,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: selected ? tokens.accentPrimary : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 16,
              color: selected ? tokens.accentPrimary : tokens.textSecondary,
            ),
            SizedBox(width: tokens.space2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: tokens.space1,
                children: <Widget>[
                  Text(
                    title,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
