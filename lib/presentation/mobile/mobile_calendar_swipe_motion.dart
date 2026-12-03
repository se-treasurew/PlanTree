/// Pure threshold, damping, and direction rules for time-period swipes.
class MobileCalendarSwipeMotion {
  const MobileCalendarSwipeMotion._();

  static const double distanceThreshold = 48;
  static const double flingDistanceThreshold = 20;
  static const double flingVelocityThreshold = 500;
  static const double freeDragDistance = 96;
  static const double extendedDragDamping = 0.55;

  static bool shouldSwitch(double distance, double velocity) {
    final bool crossed = distance.abs() >= distanceThreshold;
    final bool flung =
        distance.abs() >= flingDistanceThreshold &&
        velocity.abs() >= flingVelocityThreshold &&
        distance * velocity > 0;
    return crossed || flung;
  }

  static double followOffset(double distance) {
    final double magnitude = distance.abs();
    if (magnitude <= freeDragDistance) return distance;
    final double damped =
        freeDragDistance + (magnitude - freeDragDistance) * extendedDragDamping;
    return distance.isNegative ? -damped : damped;
  }

  /// 1 for the next period, -1 for the previous period.
  static int periodDirection(double distance) => distance < 0 ? 1 : -1;
}
