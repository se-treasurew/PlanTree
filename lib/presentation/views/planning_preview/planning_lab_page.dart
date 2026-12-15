import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/platform/backup_file_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_draft.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/repositories/planning_lab.dart';
import 'planning_dialog.dart';
import 'planning_lab_feedback.dart';
import 'planning_lab_views.dart';
import 'planning_workflow.dart';
import 'preview_workspace.dart';

class PlanningLabPage extends StatefulWidget {
  const PlanningLabPage({super.key, required this.lab, required this.files});
  final PlanningLab lab;
  final BackupFileService files;
  @override
  State<PlanningLabPage> createState() => _PlanningLabPageState();
}

class _PlanningLabPageState extends State<PlanningLabPage> {
  PlanningLab get lab => widget.lab;
  PlanningSnapshot? _data;
  LabStage _stage = LabStage.preparing;
  List<PlanningDraft> _drafts = const [];
  bool _busy = false;
  bool _again = false;
  bool _restoreRequested = false;
  bool _offline = false;
  int _pending = 0;
  String? _error;
  StreamSubscription<int>? _events;
  StreamSubscription<int>? _writes;
  Timer? _poll;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    unawaited(_sync());
    _writes = lab.localWrites.listen((_) => _queue(), onError: (Object _) {});
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!_offline &&
          _stage != LabStage.upgrade &&
          _stage != LabStage.restore &&
          _stage != LabStage.review) {
        _queue();
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce?.cancel();
    unawaited(_writes?.cancel());
    unawaited(_events?.cancel());
    unawaited(lab.close());
    super.dispose();
  }

  void _listen() {
    if (!mounted || _offline || _stage != LabStage.workspace) return;
    _events ??= lab.remoteHints.listen(
      (_) => _queue(),
      onError: (Object _) {},
      onDone: () {
        _events = null;
      },
    );
  }

  void _queue() {
    if (!mounted) return;
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 280),
      () => unawaited(_sync()),
    );
  }

  Future<void> _refresh() async {
    _pending = await lab.pending();
    _drafts = await lab.drafts();
    if (_stage == LabStage.workspace) _data = await lab.load();
  }

  Future<void> _sync({bool confirm = false, bool simulate = false}) async {
    if (!mounted) return;
    if (_busy) {
      _restoreRequested |= simulate;
      _again = true;
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_offline) {
        if (simulate) {
          // A live SSE stream may be idle until the server shuts down.
          unawaited(_events?.cancel());
          _events = null;
          await lab.simulateRestore();
        }
        if (confirm && _stage == LabStage.upgrade) {
          await lab.enable();
          _stage = LabStage.workspace;
        } else {
          _stage = await lab.connect(
            confirmedRestore: confirm && _stage == LabStage.restore,
            reviewLegacy: confirm && _stage == LabStage.review,
          );
        }
        _listen();
      }
      await _refresh();
    } on Object catch (error) {
      _error = labError(error);
      try {
        if (_stage == LabStage.preparing && await lab.hasLocalWorkspace) {
          _stage = LabStage.workspace;
        }
        if (_stage == LabStage.workspace) await _refresh();
      } on Object {
        _error = '本机数据读取失败，修改已保留。';
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_restoreRequested && _stage == LabStage.workspace && !_offline) {
          _restoreRequested = false;
          unawaited(_sync(simulate: true));
        } else if (_again) {
          _restoreRequested = false;
          _again = false;
          _queue();
        }
      }
    }
  }

  void _toggle() {
    setState(() => _offline = !_offline);
    if (_offline) {
      unawaited(_events?.cancel());
      _events = null;
    }
    unawaited(_sync());
  }

  Future<void> _review() async {
    final draft = _drafts.first;
    final apply = await reviewDraft(context, draft, _drafts.length);
    if (!mounted || apply == null) return;
    try {
      if (await withPlanningConflicts(
        context,
        (approvals) => lab.resolve(draft, apply, approvals),
      )) {
        await _sync();
      }
    } on Object catch (e) {
      if (mounted) planningMessage(context, labError(e));
    }
  }

  Future<void> _simulate() async {
    final ok = await confirmPlanningAction(
      context,
      title: '用演练库副本恢复服务',
      message: '仅在本机为当前演练服务创建快照，切换到副本并作废旧会话。两端会重新登录，核对后再恢复待发修改。原演练库仍保留。',
      confirm: '开始演练',
    );
    if (ok && mounted) await _sync(simulate: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ready = _stage == LabStage.workspace && _data != null;
    final status = _offline
        ? '离线 · $_pending 条待发'
        : _error != null
        ? '同步暂停'
        : _busy
        ? '同步中'
        : _pending > 0
        ? '$_pending 条待发'
        : _drafts.isNotEmpty
        ? '有待核对的草稿'
        : '已同步';
    return Scaffold(
      backgroundColor: t.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
            LabStrip(
              label: lab.label,
              status: ready ? status : '本机隔离演练',
              busy: _busy,
              offline: _offline,
              ready: ready,
              count: _drafts.length,
              toggle: _toggle,
              sync: () => unawaited(_sync()),
              review: () => unawaited(_review()),
              simulate: () => unawaited(_simulate()),
            ),
            if (_error != null)
              Padding(
                padding: EdgeInsets.all(t.space2),
                child: Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.semanticOverdue),
                ),
              ),
            Expanded(
              child: ready
                  ? PreviewWorkspace(
                      files: widget.files,
                      initial: _data,
                      repository: lab.repository,
                      synchronized: true,
                    )
                  : LabStart(
                      stage: _stage,
                      backup: lab.backupPath,
                      busy: _busy,
                      refresh: () => unawaited(_sync()),
                      confirm: () => unawaited(_sync(confirm: true)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
