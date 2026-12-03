import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum ScreenOrientationPreference { system, portrait, landscape }

/// Applies a temporary screen direction to the Android activity.
class ScreenOrientationService {
  ScreenOrientationService._();

  static final ScreenOrientationService instance = ScreenOrientationService._();

  Future<void>? _pending;
  Object? _owner;
  int _revision = 0;

  void request(Object owner, ScreenOrientationPreference preference) {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    if (preference == ScreenOrientationPreference.system) {
      release(owner);
      return;
    }
    _owner = owner;
    _apply(preference);
  }

  void release(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _apply(ScreenOrientationPreference.system);
  }

  void _apply(ScreenOrientationPreference preference) {
    final int revision = ++_revision;
    _pending = (_pending ?? Future<void>.value())
        .then((_) async {
          if (revision != _revision) return;
          final List<DeviceOrientation> orientations = switch (preference) {
            ScreenOrientationPreference.system => const <DeviceOrientation>[],
            ScreenOrientationPreference.portrait => const <DeviceOrientation>[
              DeviceOrientation.portraitUp,
            ],
            ScreenOrientationPreference.landscape => const <DeviceOrientation>[
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
          };
          try {
            await SystemChrome.setPreferredOrientations(orientations);
          } on PlatformException catch (error) {
            debugPrint(
              'Android screen orientation request failed (${error.code}).',
            );
          } on MissingPluginException {
            debugPrint('Android screen orientation is unavailable.');
          }
        })
        .whenComplete(() {
          if (revision == _revision) _pending = null;
        });
    unawaited(_pending);
  }
}
