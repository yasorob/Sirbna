import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/data/plans.dart';

void main() {
  const start = LatLng(24.70, 46.67);
  LatLng north(double km) => LatLng(24.70 + km / 111.195, 46.67);
  final nine = DateTime(2027, 1, 1, 9);

  Trip trip({double km = 9, LatLng? from = start}) => Trip(
        memberId: 'sara',
        name: 'School',
        to: north(km),
        radius: 0,
        startedAt: nine,
        from: from,
      );

  test('the time left goes by the distance, then by how it is going', () {
    final setOff = trip().timeLeft(start, nine);
    expect(setOff.inMinutes, closeTo(21, 2));
    // Half way after fifteen minutes: another fifteen.
    final halfWay =
        trip().timeLeft(north(4.5), nine.add(const Duration(minutes: 15)));
    expect(halfWay.inMinutes, closeTo(15, 1));
    expect(trip().timeLeft(north(9), nine), Duration.zero);
  });

  test('standing still does not make the time endless', () {
    final stuck =
        trip().timeLeft(start, nine.add(const Duration(hours: 1)));
    expect(stuck.inMinutes, lessThan(30));
    expect(trip(from: null).timeLeft(start, nine).inMinutes, closeTo(21, 2));
  });

  test('reads the plans as the server sends them', () {
    final plans = Plans.of({
      'trips': [
        {
          'member_id': 'sara', 'name': 'School', 'lat': 24.7, 'lng': 46,
          'radius': 150, 'started_at': '2027-01-01T06:00:00Z',
          'start_lat': null, 'start_lng': null,
        },
      ],
      'meetup': {
        'name': 'Park', 'lat': 24.7, 'lng': 46.6, 'meet_at': null,
        'made_by': 'dad',
      },
      'answers': {'dad': true, 'sara': false},
      'checks': [
        {
          'id': 'c', 'member_id': 'sara', 'place_id': 's', 'due': '07:05:00',
          'days': [1, 7],
        },
      ],
    });
    expect(plans.tripOf('sara')!.name, 'School');
    expect(plans.tripOf('dad'), isNull);
    expect(plans.meetup!.coming, 1);
    expect(plans.meetup!.at, isNull);
    expect(plans.checks.single.time, '07:05');
    expect(plans.checks.single.days, {1, 7});
    expect(Plans.of(const {}).trips, isEmpty);
  });

  test('a day becomes stops, distance, driving and top speed', () {
    RoutePoint at(int fromMinute, int untilMinute, double km, [int? speed]) =>
        RoutePoint(
          from: nine.add(Duration(minutes: fromMinute)),
          until: nine.add(Duration(minutes: untilMinute)),
          position: north(km),
          speed: speed,
        );
    final day = DayRoute([
      at(0, 30, 0),
      at(32, 32, 2, 80),
      at(34, 34, 4, 95),
      at(36, 60, 6),
      at(62, 70, 6.05), // around the same building
      at(200, 201, 9), // the phone was off for two hours
    ]);
    expect(day.stops.map((s) => s.stay.inMinutes), [30, 34]);
    expect(day.meters, closeTo(9000, 60));
    expect(day.driving.inMinutes, 6);
    expect(day.topSpeed, 95);
    expect(DayRoute(const []).stops, isEmpty);
  });

  test('wandering around one building is one stop, in the middle of it', () {
    RoutePoint at(int from, int until, double km) => RoutePoint(
          from: nine.add(Duration(minutes: from)),
          until: nine.add(Duration(minutes: until)),
          position: north(km),
        );
    final day = DayRoute([
      at(0, 20, 0),
      at(21, 21, 0.2), // the GPS slipped
      at(22, 50, 0.01),
      at(60, 60, 3),
      at(65, 90, 5),
    ]);
    expect(day.stops.map((s) => s.stay.inMinutes), [50, 25]);
    expect(day.legs, hasLength(3));
    expect(day.legs.first, isNull);
    expect(day.legs[1]!.meters, closeTo(4990, 40));
    expect(day.legs.last, isNull);
    expect(
      day.at(nine.add(const Duration(minutes: 55)))!.position.latitude,
      closeTo((north(0.01).latitude + north(3).latitude) / 2, 0.0005),
    );
    expect(DayRoute(const []).at(nine), isNull);
  });

  test('reads a route as the server sends it', () {
    final points = DayRoute.read([
      [1798786800, 1798787000, 24.7, 46, null],
      [1798787100, 1798787100, 24.71, 46.1, 72],
    ]);
    expect(points.last.speed, 72);
    expect(points.first.until.difference(points.first.from).inSeconds, 200);
  });
}
