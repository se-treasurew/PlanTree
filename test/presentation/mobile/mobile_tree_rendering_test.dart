import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_tree_node.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph_node.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph_scene.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_viewport.dart';

const _size = Size(390, 560);
const _tokens = AppTokens.crispLight;

class _PaintLog extends TestRecordingCanvas {
  final List<Rect> text = <Rect>[];

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    // Read metrics while the painter still owns its native paragraph.
    text.add(offset & Size(paragraph.longestLine, paragraph.height));
  }

  Iterable<Paint> paintsFor(Symbol op) => invocations
      .map((RecordedInvocation call) => call.invocation)
      .where((Invocation call) => call.memberName == op)
      .map((Invocation call) => call.positionalArguments.last as Paint);
}

TaskTreeNode _node(
  String id, {
  String? parent,
  bool folded = false,
  bool deferred = false,
}) => TaskTreeNode(
  task: TaskItem(
    id: id,
    title: folded ? '长标题不能挤掉折叠的子任务数量' : '目标$id',
    color: folded ? TaskColor.orange : null,
    granularity: parent == null ? Granularity.year : Granularity.day,
    periodKey: parent == null ? '2026' : '2026-12-13',
    originalPeriodKey: deferred
        ? '2025'
        : (parent == null ? '2026' : '2026-12-13'),
    deferCount: deferred ? 1 : 0,
    parentId: parent,
    createdAtUtcMs: 1,
    updatedAtUtcMs: 1,
  ),
  isViewHidden: false,
  children: <TaskTreeNode>[
    if (id == 'root') _node('source', parent: id),
    if (folded)
      for (int i = 0; i < 12; i++) _node('child$i', parent: id),
  ],
);

Future<MobileGoalTreeScene> _pump(
  WidgetTester tester, {
  String? focused,
  bool deferred = false,
  TreeGraphOrientation orientation = TreeGraphOrientation.vertical,
}) async {
  final layout =
      const TreeGraphLayoutService(
        nodeWidth: 196,
        nodeHeight: 86,
        verticalLevelGap: 36,
        verticalTreeGap: 28,
        canvasPadding: 8,
      ).layoutForest(
        forest: <TaskTreeNode>[
          _node('root', deferred: deferred),
          _node('folded', folded: true),
          for (int i = 0; i < 24; i++) _node('solo$i'),
        ],
        collapsedNodeIds: const <String>{'folded'},
        orientation: orientation,
      );
  final viewport = MobileGoalTreeViewport()
    ..updateGeometry(_size, Size(layout.canvasWidth, layout.canvasHeight));
  final detach = ValueNotifier<TreeDetachState>(TreeDetachState.idle);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    viewport.dispose();
    detach.dispose();
  });
  final scene = MobileGoalTreeScene(
    layout: layout,
    viewport: viewport,
    today: DateTime(2026, 12, 13),
    focusedTaskId: focused,
    onFocusTask: (_) {},
    onToggleCollapse: (_) {},
    onExpandNode: (_) {},
    onChooseParent: (_) {},
    onAddChild: (_) {},
    onReparent: (_, _) {},
    detachToolbarKey: GlobalKey(),
    detachToolbarState: detach,
  );
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: SizedBox.fromSize(size: _size, child: scene),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return scene;
}

CustomPainter _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(
      find.byKey(const ValueKey<String>('mobile_tree_backdrop')),
    )
    .painter!;

_PaintLog _record(WidgetTester tester) {
  final log = _PaintLog();
  _painter(tester).paint(log, _size);
  return log;
}

void main() {
  testWidgets(
    'deferred nodes keep a chevron below the semantic zoom threshold',
    (tester) async {
      final scene = await _pump(tester, deferred: true);
      // One connector, plus a single double chevron on the deferred root.
      expect(scene.viewport.scale, lessThan(0.38));
      expect(_record(tester).paintsFor(#drawPath), hasLength(2));
      scene.viewport.setPose(0.5, Offset.zero);
      await tester.pump();
      expect(_record(tester).paintsFor(#drawPath), hasLength(1));
      scene.viewport.setPose(1, Offset.zero);
      await tester.pump();
      expect(find.text('顺延自 2025'), findsOneWidget);
    },
  );

  testWidgets('fit keeps a screen-pixel branch and skips unreadable labels', (
    tester,
  ) async {
    for (final orientation in TreeGraphOrientation.values) {
      final scene = await _pump(tester, orientation: orientation);
      final log = _record(tester);
      final double projected =
          log.paintsFor(#drawPath).single.strokeWidth * scene.viewport.scale;
      expect(projected, greaterThanOrEqualTo(1 - 1e-6));
      if (scene.viewport.scale < 0.15) expect(log.text, isEmpty);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('structural, semantic and card tiers keep their geometry', (
    tester,
  ) async {
    final scene = await _pump(tester, focused: 'folded');
    final viewport = scene.viewport;
    final source = scene.layout.nodes.firstWhere(
      (n) => n.node.task.id == 'source',
    );
    final root = scene.layout.nodes.firstWhere((n) => n.node.task.id == 'root');
    final folded = scene.layout.nodes.firstWhere(
      (n) => n.node.task.id == 'folded',
    );
    for (final scale in <double>[0.3, 0.379, 0.38, 0.5, 0.719, 0.72, 1]) {
      viewport.setPose(scale, Offset.zero);
      await tester.pump();
      final log = _record(tester);
      List<Rect> labels(TreeGraphNodeLayout node) {
        final rect = Rect.fromLTWH(
          node.x * scale,
          node.y * scale,
          node.width * scale,
          node.height * scale,
        );
        final labels = log.text.where((r) => rect.contains(r.center)).toList();
        for (final label in labels) {
          expect(rect.contains(label.topLeft), isTrue);
          expect(rect.contains(label.bottomRight), isTrue);
          expect(label.height, greaterThanOrEqualTo(11.5));
        }
        return labels;
      }

      if (scale < 0.38) {
        expect(labels(root), hasLength(1));
        expect(labels(source), isEmpty);
      } else if (scale < 0.72) {
        expect(labels(source), hasLength(2));
        final lines = labels(folded);
        expect(lines, hasLength(2));
        expect(lines.first.overlaps(lines.last), isFalse);
        expect(
          log.paintsFor(#drawRRect).map((p) => p.color.toARGB32()),
          contains(_tokens.bgSelected.toARGB32()),
        );
      } else {
        expect(log.text, isEmpty);
        expect(find.byType(MobileGoalTreeGraphNode), findsWidgets);
        expect(find.text('+12'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('folded branches get an outline, focus also gets fill', (
    tester,
  ) async {
    for (final focused in <String?>[null, 'folded']) {
      final scene = await _pump(tester, focused: focused);
      scene.viewport.setPose(0.6, Offset.zero);
      await tester.pump();
      final paints = _record(tester).paintsFor(#drawRRect);
      expect(
        paints.any(
          (p) =>
              p.style == PaintingStyle.stroke &&
              p.color.toARGB32() == _tokens.accentPrimary.toARGB32(),
        ),
        isTrue,
      );
      expect(
        paints.any((p) => p.color.toARGB32() == _tokens.bgSelected.toARGB32()),
        focused != null,
      );
      scene.viewport.setPose(1, Offset.zero);
      await tester.pump();
      final folded = find.ancestor(
        of: find.text('+12'),
        matching: find.byType(MobileGoalTreeGraphNode),
      );
      final card = tester.widget<Container>(
        find.descendant(of: folded, matching: find.byType(Container)).first,
      );
      final box = card.decoration! as BoxDecoration;
      expect(
        box.color,
        focused == null ? _tokens.bgSurface : _tokens.bgSelected,
      );
      expect(box.border!.top.color, _tokens.accentPrimary);
    }
  });

  testWidgets(
    'drag repaints the target and preview edge without a camera change',
    (tester) async {
      final scene = await _pump(tester, focused: 'folded');
      final viewport = scene.viewport..setPose(0.6, Offset.zero);
      await tester.pump();
      Offset center(String id) => viewport.viewportFromScene(
        treeNodeBounds(
          scene.layout.nodes.singleWhere((n) => n.node.task.id == id),
        ).center,
      );
      final drag = await tester.startGesture(center('source'));
      await tester.pump(const Duration(milliseconds: 360));
      final before = _painter(tester);
      await drag.moveTo(center('folded'));
      await tester.pump();
      final hovered = _painter(tester);
      expect(hovered.shouldRepaint(before), isTrue);
      expect(_record(tester).paintsFor(#drawPath), hasLength(2));
      expect(
        _record(tester)
            .paintsFor(#drawRRect)
            .any(
              (p) =>
                  p.style == PaintingStyle.stroke &&
                  p.strokeWidth == 2 &&
                  p.color.toARGB32() == _tokens.accentPrimary.toARGB32(),
            ),
        isTrue,
      );
      await drag.moveBy(const Offset(3, 0));
      await tester.pump();
      expect(_painter(tester).shouldRepaint(hovered), isTrue);
      await drag.moveTo(center('source'));
      await tester.pump();
      expect(_record(tester).paintsFor(#drawPath), hasLength(1));
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
