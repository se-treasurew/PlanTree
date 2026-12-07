import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_color.dart';

String taskColorName(TaskColor? color) => switch (color) {
  TaskColor.red => '红色',
  TaskColor.orange => '橙色',
  TaskColor.yellow => '黄色',
  TaskColor.green => '绿色',
  TaskColor.blue => '蓝色',
  TaskColor.purple => '紫色',
  null => '无颜色',
};

/// Leaves room for the task's title and its existing status styles.
class TaskColorTitle extends StatelessWidget {
  const TaskColorTitle({
    super.key,
    required this.color,
    required this.child,
    this.labeled = true,
  });

  final TaskColor? color;
  final Widget child;
  final bool labeled;

  @override
  Widget build(BuildContext context) {
    final TaskColor? taskColor = color;
    if (taskColor == null) return child;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        TaskColorMark(color: taskColor, labeled: labeled),
        SizedBox(width: context.tokens.space1),
        Flexible(child: child),
      ],
    );
  }
}

class TaskColorText extends StatelessWidget {
  const TaskColorText(
    this.text, {
    super.key,
    required this.color,
    this.maxLines,
    this.overflow,
    this.style,
  });

  final String text;
  final TaskColor? color;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TaskColorTitle(
    color: color,
    child: Text(text, maxLines: maxLines, overflow: overflow, style: style),
  );
}

class TaskColorMark extends StatelessWidget {
  const TaskColorMark({super.key, required this.color, this.labeled = true});

  final TaskColor color;
  final bool labeled;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Widget swatch = DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.taskColor(color),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
      ),
      child: SizedBox(width: tokens.space2, height: tokens.space2),
    );
    return labeled
        ? Semantics(label: '色标：${taskColorName(color)}', child: swatch)
        : swatch;
  }
}
