import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/presentation/mobile/mobile_calendar_swipe_motion.dart';

void main() {
  test('switch threshold accepts distance or same-direction fling', () {
    expect(MobileCalendarSwipeMotion.shouldSwitch(48, 0), isTrue);
    expect(MobileCalendarSwipeMotion.shouldSwitch(-47, 0), isFalse);
    expect(MobileCalendarSwipeMotion.shouldSwitch(-30, -600), isTrue);
    expect(MobileCalendarSwipeMotion.shouldSwitch(-30, 600), isFalse);
    expect(MobileCalendarSwipeMotion.shouldSwitch(-19, -900), isFalse);
  });

  test('follow offset tracks finger then damps long drags symmetrically', () {
    expect(MobileCalendarSwipeMotion.followOffset(-60), -60);
    expect(MobileCalendarSwipeMotion.followOffset(60), 60);
    expect(MobileCalendarSwipeMotion.followOffset(120), 109.2);
    expect(MobileCalendarSwipeMotion.followOffset(-120), -109.2);
  });

  test('left swipe moves next and right swipe moves previous', () {
    expect(MobileCalendarSwipeMotion.periodDirection(-120), 1);
    expect(MobileCalendarSwipeMotion.periodDirection(120), -1);
  });
}
