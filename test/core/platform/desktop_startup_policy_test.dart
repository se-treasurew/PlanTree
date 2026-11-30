import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/desktop_lifecycle_service.dart';

void main() {
  group('DesktopStartupPolicy', () {
    test('detects --minimized argument case-insensitively', () {
      expect(DesktopStartupPolicy.hasMinimizedArg(<String>[]), isFalse);
      expect(
        DesktopStartupPolicy.hasMinimizedArg(<String>['--other']),
        isFalse,
      );
      expect(
        DesktopStartupPolicy.hasMinimizedArg(<String>['--minimized']),
        isTrue,
      );
      expect(
        DesktopStartupPolicy.hasMinimizedArg(<String>[' --MINIMIZED ']),
        isTrue,
      );
    });

    test('keeps window hidden on --minimized only when tray succeeded', () {
      const DesktopStartupPolicy silentWithTray = DesktopStartupPolicy(
        startMinimized: true,
        trayInitialized: true,
      );
      expect(silentWithTray.shouldShowWindowOnStart, isFalse);
      expect(silentWithTray.shouldPreventClose, isTrue);
    });

    test('falls back to visible window and normal close when tray fails', () {
      const DesktopStartupPolicy silentWithoutTray = DesktopStartupPolicy(
        startMinimized: true,
        trayInitialized: false,
      );
      expect(silentWithoutTray.shouldShowWindowOnStart, isTrue);
      expect(silentWithoutTray.shouldPreventClose, isFalse);
    });

    test('shows window and intercepts close on normal launch with tray', () {
      const DesktopStartupPolicy normalWithTray = DesktopStartupPolicy(
        startMinimized: false,
        trayInitialized: true,
      );
      expect(normalWithTray.shouldShowWindowOnStart, isTrue);
      expect(normalWithTray.shouldPreventClose, isTrue);
    });
  });
}
