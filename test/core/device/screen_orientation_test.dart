import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/core/device/screen_orientation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel androidSystemUi = MethodChannel('media_player/system_ui');
  final List<MethodCall> calls = <MethodCall>[];
  final List<MethodCall> nativeCalls = <MethodCall>[];

  setUp(() {
    calls.clear();
    nativeCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          calls.add(call);
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidSystemUi, (MethodCall call) async {
          nativeCalls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidSystemUi, null);
  });

  test(
    'landscape lock pins orientation before entering immersive mode',
    () async {
      const service = SystemScreenOrientationService();
      await service.lock(PlaybackOrientation.landscape);

      expect(calls.map((MethodCall call) => call.method), <String>[
        'SystemChrome.setPreferredOrientations',
        'SystemChrome.setEnabledSystemUIMode',
      ]);
      expect(calls[0].arguments, <String>[
        'DeviceOrientation.landscapeLeft',
        'DeviceOrientation.landscapeRight',
      ]);
      expect(calls[1].arguments, 'SystemUiMode.immersiveSticky');
      expect(nativeCalls.single.method, 'setImmersive');
      expect(nativeCalls.single.arguments, isTrue);
    },
  );

  test('portrait lock restores both system overlays', () async {
    const service = SystemScreenOrientationService();
    await service.lock(PlaybackOrientation.portrait);

    expect(calls.map((MethodCall call) => call.method), <String>[
      'SystemChrome.setPreferredOrientations',
      'SystemChrome.setEnabledSystemUIOverlays',
    ]);
    expect(calls[0].arguments, <String>['DeviceOrientation.portraitUp']);
    expect(calls[1].arguments, <String>[
      'SystemUiOverlay.top',
      'SystemUiOverlay.bottom',
    ]);
    expect(nativeCalls.single.arguments, isFalse);
  });

  test(
    'restore releases orientation before restoring system overlays',
    () async {
      const service = SystemScreenOrientationService();
      await service.restore();

      expect(calls.map((MethodCall call) => call.method), <String>[
        'SystemChrome.setPreferredOrientations',
        'SystemChrome.setEnabledSystemUIOverlays',
      ]);
      expect(calls[0].arguments, <dynamic>[]);
      expect(calls[1].arguments, <String>[
        'SystemUiOverlay.top',
        'SystemUiOverlay.bottom',
      ]);
      expect(nativeCalls.single.arguments, isFalse);
    },
  );

  for (final Object error in <Object>[
    PlatformException(code: 'refused'),
    MissingPluginException(),
  ]) {
    test(
      'lock and restore attempt both calls after ${error.runtimeType}',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (
              MethodCall call,
            ) async {
              calls.add(call);
              throw error;
            });
        const service = SystemScreenOrientationService();

        await service.lock(PlaybackOrientation.landscape);
        expect(calls, hasLength(2));
        expect(nativeCalls.single.arguments, isTrue);
        calls.clear();
        nativeCalls.clear();
        await service.restore();
        expect(calls, hasLength(2));
        expect(nativeCalls.single.arguments, isFalse);
      },
    );

    test(
      'native immersive ${error.runtimeType} keeps the portable calls',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(androidSystemUi, (MethodCall call) async {
              nativeCalls.add(call);
              throw error;
            });
        const service = SystemScreenOrientationService();

        await service.lock(PlaybackOrientation.landscape);
        expect(calls.map((MethodCall call) => call.method), <String>[
          'SystemChrome.setPreferredOrientations',
          'SystemChrome.setEnabledSystemUIMode',
        ]);
        expect(nativeCalls.single.method, 'setImmersive');
        expect(nativeCalls.single.arguments, isTrue);
        calls.clear();
        nativeCalls.clear();
        await service.restore();
        expect(calls.map((MethodCall call) => call.method), <String>[
          'SystemChrome.setPreferredOrientations',
          'SystemChrome.setEnabledSystemUIOverlays',
        ]);
        expect(nativeCalls.single.method, 'setImmersive');
        expect(nativeCalls.single.arguments, isFalse);
      },
    );
  }
}
