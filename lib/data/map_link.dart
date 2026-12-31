import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A place that was shared from a map app, such as Google Maps.
@immutable
class SharedSpot {
  const SharedSpot({this.name = '', this.position, this.isExact = true});

  final String name;

  /// Null when the link doesn't say where it is.
  final LatLng? position;

  /// False when the link only told about where it is.
  final bool isExact;
}

/// There is no map link in what was shared.
class NoMapLink implements Exception {
  const NoMapLink();
}

/// The link couldn't be opened. In a browser a short one never can: Google
/// doesn't let other pages read it.
class MapLinkFailed implements Exception {
  const MapLinkFailed({this.isShort = false});

  final bool isShort;
}

/// Reads what a map app shares: a name and a link, which is mostly a short one
/// that has to be opened to learn where it leads. This phone opens it itself,
/// so only Google learns of it, and it needs no key.
class MapLinks {
  MapLinks({http.Client? client, this.inBrowser = kIsWeb})
      : _client = client ?? http.Client();

  /// Replaced in tests, which have no network.
  static MapLinks shared = MapLinks();

  final http.Client _client;
  final bool inBrowser;

  /// Whether other apps can share to this one. See ShareActivity.kt.
  static bool get canBeShared =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static final _link = RegExp(r'(?:https?://|geo:)\S+', caseSensitive: false);
  static final _google =
      RegExp(r'(^|\.)google\.(com|[a-z]{2}|com?\.[a-z]{2})$');

  static Uri? find(String text) {
    for (final match in _link.allMatches(text)) {
      final uri = Uri.tryParse(match[0]!);
      if (uri != null && _isMap(uri)) return uri;
    }
    return null;
  }

  static bool _isShort(Uri uri) =>
      uri.host == 'maps.app.goo.gl' ||
      uri.host == 'g.co' ||
      uri.host == 'goo.gl';

  static bool _isGoogle(Uri uri) =>
      (uri.isScheme('https') || uri.isScheme('http')) &&
      (_isShort(uri) || _google.hasMatch(uri.host));

  static bool _isMap(Uri uri) =>
      uri.isScheme('geo') ||
      uri.host == 'maps.apple.com' ||
      (_isGoogle(uri) &&
          (_isShort(uri) ||
              uri.host.startsWith('maps.') ||
              uri.path.startsWith('/maps')));

  Future<SharedSpot> open(String text) async {
    final link = find(text);
    if (link == null) throw const NoMapLink();
    final name = _nameIn(text);
    var uri = link;
    var known = name;
    String? number;
    for (var hop = 0; hop < 8; hop++) {
      if (known.isEmpty) known = nameOf(uri);
      number ??= _numberIn('$uri');
      final position = positionOf(uri);
      if (position != null) return SharedSpot(name: known, position: position);
      if (!_isGoogle(uri)) break;
      if (inBrowser) {
        if (_isShort(uri)) throw const MapLinkFailed(isShort: true);
        break;
      }
      final (next, page) = await _step(uri);
      if (next != null) {
        uri = _pastConsent(next);
        continue;
      }
      final about = number == null ? null : placeNumberPosition(number);
      final onPage = positionOnPage(page, near: about);
      if (onPage != null) return SharedSpot(name: known, position: onPage);
      break;
    }
    return SharedSpot(
      name: known,
      position: number == null ? null : placeNumberPosition(number),
      isExact: false,
    );
  }

  /// Where a link leads, or the page at its end.
  Future<(Uri?, String)> _step(Uri uri) async {
    try {
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['User-Agent'] = 'Sirbna (github.com/yasorob/Sirbna)';
      final answer =
          await _client.send(request).timeout(const Duration(seconds: 12));
      final to = answer.headers['location'];
      if (to != null && answer.statusCode ~/ 100 == 3) {
        await answer.stream.drain<void>();
        return (uri.resolve(to), '');
      }
      if (answer.statusCode != 200) throw const MapLinkFailed();
      final bytes =
          await answer.stream.toBytes().timeout(const Duration(seconds: 15));
      return (null, utf8.decode(bytes, allowMalformed: true));
    } on MapLinkFailed {
      rethrow;
    } on Object catch (e) {
      debugPrint('The map link did not open: $e');
      throw const MapLinkFailed();
    }
  }

  /// In some countries Google first asks about cookies, with the real address
  /// inside that one.
  static Uri _pastConsent(Uri uri) {
    if (!uri.host.startsWith('consent.')) return uri;
    return Uri.tryParse(uri.queryParameters['continue'] ?? '') ?? uri;
  }

  // Reading -------------------------------------------------------------------

  static const _number = r'(-?\d{1,3}(?:\.\d+)?)';
  static final _pair = RegExp('^(?:loc:)?\\s*$_number\\s*,\\s*$_number');
  static final _marked = RegExp('!3d$_number!4d$_number');
  static final _camera = RegExp('/@$_number,$_number');
  static final _inPath =
      RegExp('/(?:search|place|dir/[^/]*)/$_number,\\s*$_number(?:/|\$)');
  static final _placeNumber = RegExp('0x([0-9a-f]{12,16}):0x[0-9a-f]+');

  @visibleForTesting
  static LatLng? positionOf(Uri uri) {
    if (uri.isScheme('geo')) {
      // geo:0,0?q=24.7,46.6(Name) says it in the question.
      final asked = _pair.firstMatch(_query(uri)['q'] ?? '');
      return _valid(asked) ?? _valid(_pair.firstMatch(uri.path));
    }
    final whole = _decoded('$uri');
    final marked = _valid(_marked.firstMatch(whole));
    if (marked != null) return marked;
    final query = _query(uri);
    for (final key in ['q', 'query', 'll', 'destination', 'daddr', 'center']) {
      final found = _valid(_pair.firstMatch(query[key] ?? ''));
      if (found != null) return found;
    }
    return _valid(_inPath.firstMatch(_decoded(uri.path))) ??
        _valid(_camera.firstMatch(whole));
  }

  @visibleForTesting
  static String nameOf(Uri uri) {
    final query = _query(uri);
    final parts = uri.path.split('/');
    final at = parts.indexOf('place');
    final String raw;
    if (at >= 0 && at + 1 < parts.length) {
      raw = _decoded(parts[at + 1]);
    } else if (uri.isScheme('geo')) {
      final label = RegExp(r'\(([^)]+)\)').firstMatch(query['q'] ?? '');
      raw = label?.group(1) ?? '';
    } else {
      raw = query['q'] ?? query['query'] ?? '';
    }
    if (raw.startsWith('data=') || raw.startsWith('@')) return '';
    // The address follows the name.
    return _asName(raw.split(RegExp('[,،]')).first);
  }

  static String _nameIn(String text) {
    for (final line in text.split('\n')) {
      final words = line.replaceAll(_link, '').trim();
      // What follows a name is its address.
      if (words.isNotEmpty) return _asName(words);
    }
    return '';
  }

  /// What a map app writes where there is no name, or only a position.
  static final _nameless = RegExp(
    r'''^(dropped pin|pinned location|دبوس.*|موقع مث.*|[\d\s.,°'"′″+-]*([NSEW][\d\s.,°'"′″+-]*){0,2})$''',
    caseSensitive: false,
  );

  static String _asName(String raw) {
    final name = raw.trim();
    if (_nameless.hasMatch(name)) return '';
    return name.length > 40 ? name.substring(0, 40).trim() : name;
  }

  static String? _numberIn(String link) =>
      _placeNumber.firstMatch(_decoded(link).toLowerCase())?[1];

  /// A place page says where it is in several ways. With [near], what is far
  /// from there is some other place on the page.
  @visibleForTesting
  static LatLng? positionOnPage(String page, {LatLng? near}) {
    bool fits(LatLng? p) =>
        p != null &&
        (near == null || const Distance().as(LengthUnit.Kilometer, p, near) < 15);
    final text = page.replaceAll('%2C', ',').replaceAll('%21', '!');
    for (final pattern in [
      _marked,
      RegExp('[?&;](?:center|markers)=[^"&]*?$_number,$_number'),
      if (near != null) RegExp('\\[null,null,$_number,$_number\\]'),
    ]) {
      for (final match in pattern.allMatches(text)) {
        final position = _valid(match);
        if (fits(position)) return position;
      }
    }
    return null;
  }

  /// The first half of Google's number for a place is a cell on the globe, in
  /// the public S2 numbering. For most places it is within a few hundred
  /// meters, for some a few kilometers off, so it only tells about where.
  @visibleForTesting
  static LatLng? placeNumberPosition(String hex) {
    final number = BigInt.tryParse(hex, radix: 16);
    if (number == null || number == BigInt.zero) return null;
    int bits(int shift, int mask) =>
        ((number >> shift) & BigInt.from(mask)).toInt();
    final face = bits(61, 7);
    if (face > 5) return null;
    const turns = [1, 0, 0, 3];
    const steps = [
      [0, 1, 3, 2],
      [0, 2, 3, 1],
      [3, 2, 0, 1],
      [3, 1, 0, 2],
    ];
    var turn = face & 1;
    var i = 0.0;
    var j = 0.0;
    var size = 0.5;
    for (var k = 0; k < 30; k++) {
      final at = bits(2 * (29 - k) + 1, 3);
      final step = steps[turn][at];
      i += (step >> 1) * size;
      j += (step & 1) * size;
      size /= 2;
      turn ^= turns[at];
    }
    double flat(double s) =>
        s >= 0.5 ? (4 * s * s - 1) / 3 : (1 - 4 * (1 - s) * (1 - s)) / 3;
    final u = flat(i);
    final v = flat(j);
    final (x, y, z) = switch (face) {
      0 => (1.0, u, v),
      1 => (-u, 1.0, v),
      2 => (-u, -v, 1.0),
      3 => (-1.0, -v, -u),
      4 => (v, -1.0, -u),
      _ => (v, u, -1.0),
    };
    return LatLng(
      atan2(z, sqrt(x * x + y * y)) * 180 / pi,
      atan2(y, x) * 180 / pi,
    );
  }

  static LatLng? _valid(RegExpMatch? match) {
    if (match == null) return null;
    final lat = double.parse(match[1]!);
    final lng = double.parse(match[2]!);
    if (lat.abs() > 90 || lng.abs() > 180 || (lat == 0 && lng == 0)) return null;
    return LatLng(lat, lng);
  }

  static Map<String, String> _query(Uri uri) {
    try {
      return uri.queryParameters;
    } on Object {
      return const {};
    }
  }

  static String _decoded(String text) {
    try {
      return Uri.decodeComponent(text.replaceAll('+', ' '));
    } on Object {
      return text;
    }
  }
}
