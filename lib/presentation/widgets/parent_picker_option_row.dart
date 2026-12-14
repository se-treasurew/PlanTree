import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/parent_candidate.dart';
import '../../domain/models/task_status.dart';
import 'period_formatters.dart';
import 'period_range_tooltip.dart';

/// Compact Linear Crisp Light section header inside the parent task picker.
class ParentPickerSectionHeader extends StatelessWidget {
  const ParentPickerSectionHeader({super.key, required this.title, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(top: tokens.space2, bottom: tokens.space1),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: tokens.space1,
        children: <Widget>[
          Text(
            title,
            style: textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
              letterSpacing: 0.4,
            ),
          ),
          if (count != null)
            Text(
              '$count',
              style: AppTheme.tabular(
                (textTheme.labelSmall ?? const TextStyle())
                    .copyWith(color: tokens.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Soft inline pills denoting cross-period attachment and non-TODO status.
class ParentCandidateMetaPills extends StatelessWidget {
  const ParentCandidateMetaPills({
    super.key,
    required this.entry,
    this.highlighted = false,
  });

  final ParentCandidateEntry entry;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    if (!entry.isCrossPeriod && !entry.isFinished) {
      return const SizedBox.shrink();
    }
    final AppTokens tokens = context.tokens;
    final List<Widget> pills = <Widget>[
      if (entry.isCrossPeriod)
        _MetaPill(
          label: '跨周期',
          bg: highlighted ? tokens.bgSurface : tokens.bgHover,
          border: highlighted ? tokens.accentPrimary : tokens.borderStrong,
          fg: highlighted ? tokens.accentPrimary : tokens.textSecondary,
        ),
      if (entry.task.status == TaskStatus.done)
        _MetaPill(
          label: '已完成',
          bg: tokens.bgSurface,
          border: tokens.borderSubtle,
          fg: tokens.semanticDone,
        )
      else if (entry.task.status == TaskStatus.cancelled)
        _MetaPill(
          label: '已取消',
          bg: tokens.bgSurface,
          border: tokens.borderSubtle,
          fg: tokens.textMuted,
        ),
    ];

    return Wrap(spacing: tokens.space1, runSpacing: tokens.space1, children: pills);
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label, required this.bg, required this.border, required this.fg,
  });

  final String label;
  final Color bg, border, fg;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle base =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(color: border, width: tokens.borderWidth),
      ),
      child: Text(
        label,
        style: base.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: fg,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Hoverable Linear Crisp Light candidate row inside the parent task picker.
class ParentPickerOptionRow extends StatefulWidget {
  const ParentPickerOptionRow({
    super.key,
    required this.selected,
    required this.onTap,
    this.entry,
    this.plainLabel,
  }) : assert(entry != null || plainLabel != null);

  final bool selected;
  final VoidCallback onTap;
  final ParentCandidateEntry? entry;
  final String? plainLabel;

  @override
  State<ParentPickerOptionRow> createState() => _ParentPickerOptionRowState();
}

class _ParentPickerOptionRowState extends State<ParentPickerOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ParentCandidateEntry? entry = widget.entry;
    final bool touchTarget =
        Theme.of(context).platform == TargetPlatform.android;
    final bool muted = entry != null && entry.isFinished && !widget.selected;
    final bool stack = touchTarget || MediaQuery.textScalerOf(context).scale(12) > 15;
    final Widget title = Text(
      entry?.task.title ?? widget.plainLabel!,
      maxLines: stack ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.bodySmall?.copyWith(
        color: widget.selected
            ? tokens.accentPrimary
            : (muted ? tokens.textMuted : tokens.textPrimary),
        fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
        decoration: entry?.task.status == TaskStatus.done
            ? TextDecoration.lineThrough
            : TextDecoration.none,
      ),
    );
    final Widget? badge = entry == null ? null : PeriodRangeTooltip(
      granularity: entry.task.granularity, periodKey: entry.task.periodKey,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: tokens.bgSurface, borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
        ),
        child: Text(
          PeriodFormatters.formatPeriodBadge(entry.task.granularity, entry.task.periodKey),
          style: AppTheme.tabular((textTheme.labelSmall ?? const TextStyle()).copyWith(
            fontSize: 10.5, color: muted ? tokens.textMuted : tokens.textSecondary,
          )),
        ),
      ),
    );
    final Widget? pills = entry != null && (entry.isCrossPeriod || entry.isFinished)
        ? ParentCandidateMetaPills(entry: entry, highlighted: widget.selected)
        : null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          constraints: BoxConstraints(
            minHeight: touchTarget ? tokens.touchTargetMin : 0,
          ),
          margin: const EdgeInsets.only(bottom: 4),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? tokens.bgSelected
                : (_hovered ? tokens.bgHover : tokens.bgCanvas),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: widget.selected ? tokens.accentPrimary : tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: Row(
            spacing: tokens.space2,
            children: <Widget>[
              if (stack)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: tokens.space1,
                    children: <Widget>[
                      if (badge != null) Wrap(
                        spacing: tokens.space1,
                        runSpacing: tokens.space1,
                        children: <Widget>[badge, ?pills],
                      ),
                      title,
                    ],
                  ),
                ),
              if (!stack) ...<Widget>[
                ?badge,
                Expanded(child: title),
                ?pills,
              ],
              if (widget.selected)
                Icon(Icons.check_rounded, size: 15, color: tokens.accentPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
