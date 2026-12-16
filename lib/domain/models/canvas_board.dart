import '../../core/utils/period_key_utils.dart';
import 'domain_exception.dart';

/// Top-left corner in unscaled canvas units. Negative coordinates are valid.
typedef CanvasPlacement = ({double x, double y, bool locked});

final class CanvasBoard {
  CanvasBoard({
    required this.key,
    this.free = false,
    this.revision = 0,
    Map<String, CanvasPlacement> positions = const {},
  }) : positions = Map.unmodifiable(positions) {
    if (key != goalKey &&
        !(key.startsWith('time:') &&
            PeriodKeyUtils.isValidMonthKey(key.substring(5)))) {
      throw const DomainValidationException('画布月份无效。');
    }
    for (final entry in positions.entries) {
      final p = entry.value;
      if (entry.key.trim().isEmpty ||
          !p.x.isFinite ||
          !p.y.isFinite ||
          p.x.abs() > coordinateLimit ||
          p.y.abs() > coordinateLimit) {
        throw const DomainValidationException('节点位置超出画布范围。');
      }
    }
  }

  static const goalKey = 'goal';
  static String timeKey(DateTime month) =>
      'time:${PeriodKeyUtils.formatMonthKey(month)}';
  static const coordinateLimit = 10000000.0;

  final String key;
  final bool free;
  final int revision;
  final Map<String, CanvasPlacement> positions;

  CanvasBoard changed({
    required bool free,
    required Map<String, CanvasPlacement> updates,
  }) {
    for (final entry in updates.entries) {
      final old = positions[entry.key];
      if (old != null &&
          old.locked &&
          (old.x != entry.value.x || old.y != entry.value.y)) {
        throw const DomainValidationException('请先解锁节点位置。');
      }
    }
    return CanvasBoard(
      key: key,
      free: free,
      revision: revision + 1,
      positions: {...positions, ...updates},
    );
  }
}
