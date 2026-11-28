import 'dart:async';
import 'dart:io';

import '../models/playback_plan.dart';

/// Native HTTP seeking can lose range support when it reopens a redirected
/// Emby stream. Verify the redirect with a nonzero byte range before handing
/// its final URL to the player. The result belongs to this open only.
Future<({PlaybackPlan plan, int length})?> resolveWatchMediaRedirect(
  PlaybackPlan plan, {
  required String userAgent,
  Duration timeout = const Duration(seconds: 4),
}) async {
  final original = Uri.tryParse(plan.url);
  if (plan.mode != PlaybackMode.direct ||
      original == null ||
      !{'http', 'https'}.contains(original.scheme) ||
      original.host.isEmpty ||
      original.userInfo.isNotEmpty) {
    return null;
  }
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..autoUncompress = false
    ..userAgent = userAgent;
  Future<({PlaybackPlan plan, int length})?> resolve() async {
    var uri = original;
    var headers = plan.headers;
    for (var redirects = 0; redirects <= 5; redirects++) {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=1-1');
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close();
      if (!response.isRedirect) {
        final range = response.headers.value(HttpHeaders.contentRangeHeader);
        final sizeMatch = RegExp(r'^bytes 1-1/([1-9]\d*)$')
            .firstMatch(range ?? '');
        final length = int.tryParse(sizeMatch?.group(1) ?? '') ?? 0;
        final type = response.headers.contentType?.mimeType.toLowerCase() ?? '';
        if (redirects > 0 &&
            length > 1 &&
            !type.startsWith('text/') &&
            !type.contains('mpegurl') &&
            !type.contains('dash+xml') &&
            response.statusCode == HttpStatus.partialContent &&
            (await response.fold<int>(0, (n, bytes) {
                  if (n + bytes.length > 1) throw const FormatException();
                  return n + bytes.length;
                })) ==
                1) {
          return (
            plan: plan.copyWith(url: uri.toString(), headers: headers),
            length: length,
          );
        }
        return null;
      }
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null) return null;
      final next = uri.resolve(location);
      if (next.host.isEmpty ||
          next.userInfo.isNotEmpty ||
          !(next.scheme == 'https' ||
              (next.scheme == 'http' && next.origin == uri.origin))) {
        return null;
      }
      if (next.origin != uri.origin) headers = const {};
      // The redirect body is not part of the media. Releasing it permits
      // connection reuse without waiting for a media response body.
      await response.drain<void>();
      uri = next;
    }
    return null;
  }

  try {
    return await resolve().timeout(timeout);
  } on Exception {
    return null;
  } finally {
    client.close(force: true);
  }
}
