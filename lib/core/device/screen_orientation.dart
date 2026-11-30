import 'package:flutter/services.dart';

/// Screen orientations the player offers (S77).
///
/// The player opens in [landscape]; the control in both layouts switches to
/// the other mode and pins the device to it.
enum PlaybackOrientation { landscape, portrait }

/// Locks the screen to a playback orientation and releases the lock again.
///
/// Landscape playback hides the system bars; portrait and [restore] bring them
/// back. Orientation and system-bar requests are independent so a platform that
/// rejects one still receives the other.
///
/// Abstract so widget tests can record the calls without touching the
/// `flutter/platform` channel, the same trade-off as `PipController` and
/// `BrightnessService`.
abstract interface class ScreenOrientationService {
  /// Pins the screen to [orientation].
  Future<void> lock(PlaybackOrientation orientation);

  /// Releases the pin so the rest of the app follows the device again.
  Future<void> restore();
}

/// [ScreenOrientationService] backed by [SystemChrome].
///
/// Desktop platforms have no screen rotation, where the platform request is
/// rejected or missing; the service swallows that instead of failing playback,
/// and the layout mode still works on its own.
class SystemScreenOrientationService implements ScreenOrientationService {
  const SystemScreenOrientationService();

  static const MethodChannel _androidSystemUi = MethodChannel(
    'media_player/system_ui',
  );

  static const List<DeviceOrientation> _landscapeOrientations =
      <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ];

  static const List<DeviceOrientation> _portraitOrientations =
      <DeviceOrientation>[DeviceOrientation.portraitUp];

  @override
  Future<void> lock(PlaybackOrientation orientation) async {
    await _setOrientations(
      orientation == PlaybackOrientation.landscape
          ? _landscapeOrientations
          : _portraitOrientations,
    );
    await _setSystemUi(
      orientation == PlaybackOrientation.landscape
          ? SystemUiMode.immersiveSticky
          : null,
    );
  }

  /// An empty list is `SystemChrome`'s "follow the platform default" value,
  /// which is what every page outside the player used before S77.
  @override
  Future<void> restore() async {
    await _setOrientations(const <DeviceOrientation>[]);
    await _setSystemUi(null);
  }

  Future<void> _setOrientations(List<DeviceOrientation> orientations) async {
    try {
      await SystemChrome.setPreferredOrientations(orientations);
    } on MissingPluginException {
      // No rotation on this platform (desktop, tests).
    } on PlatformException {
      // A refused request must not break playback.
    }
  }

  Future<void> _setSystemUi(SystemUiMode? mode) async {
    try {
      if (mode == null) {
        await SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      } else {
        await SystemChrome.setEnabledSystemUIMode(mode);
      }
    } on MissingPluginException {
      // No system-bar control on this platform.
    } on PlatformException {
      // A refused request must not break playback.
    }
    try {
      // Flutter ignores immersive mode at targetSdk 36; Android applies the
      // same request through WindowInsetsController.
      await _androidSystemUi.invokeMethod<void>('setImmersive', mode != null);
    } on MissingPluginException {
      // No Android activity on this platform.
    } on PlatformException {
      // The SystemChrome request above remains the portable fallback.
    }
  }
}
