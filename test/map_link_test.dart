import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/map_link.dart';

void main() {
  /// A Google that knows where these links lead. Anything that doesn't start
  /// with http is a page.
  MapLinks google(Map<String, String> answers, {bool inBrowser = false}) =>
      MapLinks(
        inBrowser: inBrowser,
        client: MockClient((request) async {
          final answer = answers['${request.url}'];
          if (answer == null) return http.Response('', 404);
          return answer.startsWith('http')
              ? http.Response('', 302, headers: {'location': answer})
              : http.Response(answer, 200);
        }),
      );
  const short = 'https://maps.app.goo.gl/abc123';
  const tower = '0x47e66e2964e34e2d:0x8ddca9ee380ef7e0';

  void at(SharedSpot spot, double lat, double lng) {
    expect(spot.position!.latitude, closeTo(lat, 0.0001));
    expect(spot.position!.longitude, closeTo(lng, 0.0001));
  }

  test('a shared place opens with its name and spot', () async {
    final spot = await google({
      short:
          'https://www.google.com/maps/place/%D8%A8%D8%B1%D8%AC/@24.70,46.60,17z/data=!3m1!4b1!4m6!3m5!1s$tower!8m2!3d24.7113!4d46.6744!16s?entry=tts',
    }).open('برج المملكة\n$short');
    at(spot, 24.7113, 46.6744);
    expect((spot.name, spot.isExact), ('برج المملكة', true));
  });

  test('a dropped pin has no name', () async {
    for (final to in [
      'https://www.google.com/maps/search/24.7113,+46.6744?entry=tts',
      'https://maps.google.com/maps?q=24.7113,46.6744',
      'https://www.google.com/maps?ll=24.7113%2C46.6744',
      "https://www.google.com/maps/place/24%C2%B042'40.7%22N+46%C2%B040'27.8%22E/@24.7113,46.6744,17z",
    ]) {
      final spot =
          await google({short: to}).open('Dropped pin\nNear Olaya St\n$short');
      at(spot, 24.7113, 46.6744);
      expect(spot.name, '', reason: to);
    }
  });

  test('the spot is read from the page when the address lacks it', () async {
    const place = 'https://www.google.com/maps/place/Tower/data=!4m2!3m1!1s$tower';
    final spot = await google({
      short: 'https://consent.google.com/ml?continue=${Uri.encodeComponent(place)}',
      // The first is another place, far away.
      place: 'x !3d10.5!4d20.5 y !3d48.8583!4d2.2944 z',
    }).open(short);
    at(spot, 48.8583, 2.2944);
    expect((spot.name, spot.isExact), ('Tower', true));
  });

  test('without that, it says that it is only about there', () async {
    const place = 'https://www.google.com/maps/place/Tower/data=!4m2!3m1!1s$tower';
    final about = await google({short: place, place: 'nothing'}).open(short);
    expect(about.isExact, isFalse);
    expect(
      const Distance().as(
        LengthUnit.Kilometer,
        about.position!,
        const LatLng(48.8583, 2.2944),
      ),
      lessThan(5),
    );
    const search = 'https://www.google.com/maps?q=Some+Shop,+Riyadh';
    final unknown = await google({short: search, search: 'nothing'}).open(short);
    expect((unknown.name, unknown.position), ('Some Shop', null));
  });

  test('Google’s numbers are read as the public S2 cells they are', () {
    for (final (hex, lat, lng) in [
      ('6b12ae37b47f5b37', -33.86697, 151.19587),
      ('89c259a9b3117469', 40.74807, -73.98495),
      ('3e2f03890d489399', 24.68800, 46.72243),
      ('47e66e2964e34e2d', 48.85981, 2.32840),
    ]) {
      final p = MapLinks.placeNumberPosition(hex)!;
      expect(p.latitude, closeTo(lat, 0.0001));
      expect(p.longitude, closeTo(lng, 0.0001));
    }
  });

  test('other map links, and no link at all', () async {
    final none = google({});
    at(await none.open('geo:0,0?q=24.7,46.6(Our%20farm)'), 24.7, 46.6);
    expect((await none.open('geo:0,0?q=24.7,46.6(Our%20farm)')).name, 'Our farm');
    at(await none.open('https://maps.apple.com/?ll=24.7,46.6&q=Farm'), 24.7, 46.6);
    for (final text in [
      'hello',
      'https://example.com/maps/@24.7,46.6',
      'https://google.evil.com/maps/@24.7,46.6',
      'https://www.google.com/search?q=24.7,46.6',
    ]) {
      await expectLater(none.open(text), throwsA(isA<NoMapLink>()));
    }
    await expectLater(none.open(short), throwsA(isA<MapLinkFailed>()));
  });

  test('it never follows a link away from Google', () async {
    final asked = <Uri>[];
    final links = MapLinks(
      inBrowser: false,
      client: MockClient((request) async {
        asked.add(request.url);
        return http.Response('', 302, headers: {'location': 'https://example.com/x'});
      }),
    );
    expect((await links.open(short)).position, isNull);
    expect(asked, [Uri.parse(short)]);
  });

  test('a browser opens what needs no opening', () async {
    final links = google({}, inBrowser: true);
    at(await links.open('https://www.google.com/maps/@24.7,46.6,17z'), 24.7, 46.6);
    await expectLater(
      links.open(short),
      throwsA(isA<MapLinkFailed>().having((e) => e.isShort, 'short', true)),
    );
  });
}
