import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_player/core/network/endpoint_kind.dart';
import 'package:media_player/data/models/playback_plan.dart';
import 'package:media_player/data/playback/watch_media_redirect.dart';

void main() {
  late HttpServer origin;
  late PlaybackPlan plan;
  setUp(() async {
    origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    plan = PlaybackPlan(
      itemId: 'movie',
      mode: PlaybackMode.direct,
      endpointKind: EndpointKind.lan,
      url: 'http://127.0.0.1:${origin.port}/start',
      headers: const {'X-Emby-Token': 'test-session'},
      mediaSourceId: 'source',
      playSessionId: 'session',
      startAt: const Duration(seconds: 224),
    );
  });
  tearDown(() => origin.close(force: true));

  test(
    'passes a validated same-origin redirect to the native player',
    () async {
      final requests = <String>[];
      origin.listen((r) async {
        requests.add(r.uri.path);
        expect(r.headers.value('X-Emby-Token'), 'test-session');
        expect(r.headers.value('range'), 'bytes=1-1');
        expect(r.headers.value('user-agent'), 'TestPlayer');
        if (r.uri.path == '/start') {
          await r.response.redirect(Uri.parse('/movie'));
        } else {
          r.response.statusCode = 206;
          r.response.headers.contentType = ContentType.binary;
          r.response.headers.set('Content-Range', 'bytes 1-1/5956498907');
          r.response.add([7]);
          await r.response.close();
        }
      });
      final selected = await resolveWatchMediaRedirect(
        plan,
        userAgent: 'TestPlayer',
      );
      expect(selected?.length, 5956498907);
      expect(requests, ['/start', '/movie']);
      expect(Uri.parse(selected!.plan.url).path, '/movie');
      expect(selected.plan.headers, plan.headers);
      expect(selected.plan.startAt, plan.startAt);
      expect(selected.plan.playSessionId, plan.playSessionId);
      expect(Uri.parse(plan.url).path, '/start');
    },
  );

  for (final (code, range, body) in [
    (200, '', [0]),
    (206, 'bytes 0-0/10', [0]),
    (206, 'bytes 1-1/10', [0, 1]),
  ]) {
    test(
      'retains the original plan for an invalid range ($code, $range, ${body.length} bytes)',
      () async {
        origin.listen((r) async {
          if (r.uri.path == '/start') {
            await r.response.redirect(Uri.parse('/movie'));
          } else {
            r.response.statusCode = code;
            r.response.headers.contentType = ContentType.binary;
            if (range.isNotEmpty) {
              r.response.headers.set('Content-Range', range);
            }
            r.response.add(body);
            await r.response.close();
          }
        });
        expect(
          await resolveWatchMediaRedirect(plan, userAgent: 'TestPlayer'),
          isNull,
        );
      },
    );
  }

  test('a byte-range capable playlist stays on its original URL', () async {
    origin.listen((r) async {
      if (r.uri.path == '/start') {
        await r.response.redirect(Uri.parse('/manifest'));
      } else {
        r.response.statusCode = 206;
        r.response.headers.contentType = ContentType(
          'application',
          'vnd.apple.mpegurl',
        );
        r.response.headers.set('Content-Range', 'bytes 1-1/40');
        r.response.add([35]);
        await r.response.close();
      }
    });
    expect(
      await resolveWatchMediaRedirect(plan, userAgent: 'TestPlayer'),
      isNull,
    );
  });

  test(
    'does not send session credentials to a different cleartext origin',
    () async {
      final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => other.close(force: true));
      var received = false;
      other.listen((r) {
        received = true;
        unawaited(r.response.close());
      });
      origin.listen(
        (r) => r.response.redirect(
          Uri.parse('http://127.0.0.1:${other.port}/video'),
        ),
      );
      expect(
        await resolveWatchMediaRedirect(plan, userAgent: 'TestPlayer'),
        isNull,
      );
      expect(received, isFalse);
    },
  );

  test(
    'a delayed redirect cannot hold startup past the probe deadline',
    () async {
      final arrived = Completer<void>();
      origin.listen((r) => arrived.complete());
      final result = await resolveWatchMediaRedirect(
        plan,
        userAgent: 'TestPlayer',
        timeout: const Duration(milliseconds: 150),
      );
      expect(arrived.isCompleted, isTrue);
      expect(result, isNull);
    },
  );
}
