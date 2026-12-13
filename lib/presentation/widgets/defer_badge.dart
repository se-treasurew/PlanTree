import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';

/// A deferral is task history. Current overdue status has its own treatment.
class DeferBadge extends StatelessWidget {
  const DeferBadge({super.key, required this.count});

  final int count;

  static const double iconSize = 12;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Tooltip(
      message: '顺延 $count 次',
      excludeFromSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: tokens.space1),
        decoration: BoxDecoration(
          color: tokens.bgHover,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.undo_rounded,
              size: iconSize,
              color: tokens.textSecondary,
            ),
            SizedBox(width: tokens.space1),
            Flexible(
              child: Text(
                '$count',
                semanticsLabel: '顺延 $count 次',
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: AppTheme.tabular(Theme.of(context).textTheme.labelSmall!)
                    .copyWith(
                      fontSize: 11,
                      height: 1.15,
                      color: tokens.textSecondary,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
