import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _distance = Distance();

double _meters(LatLng a, LatLng b) => _distance.as(LengthUnit.Meter, a, b);

/// Someone on their way somewhere, until they arrive.
class Trip {
  const Trip({
    required this.memberId,
    required this.name,
    required this.to,
    required this.radius,
    required this.startedAt,
    this.from,
  });

  final String memberId;
  final String name;
  final LatLng to;
  final double radius;
  final DateTime startedAt;
  final LatLng? from;

  double metersLeft(LatLng at) => math.max(0, _meters(at, to) - radius);

  /// About how long it still takes from [at]. There is no free service that
  /// knows the traffic, so this goes by the distance and by how fast the
  /// person has come closer so far. Roads are longer than a straight line.
  Duration timeLeft(LatLng at, DateTime now) {
    const bend = 1.3;
    final left = metersLeft(at) * bend;
    final from = this.from;
    final whole = from == null ? left : _meters(from, to) * bend;
    // Meters per second: around the corner, across town, between cities.
    final usual = whole < 2500
        ? 4.0
        : whole < 30000
            ? 9.0
            : 22.0;
    final seconds = now.difference(startedAt).inSeconds;
    final done = whole - left;
    var speed = usual;
    if (from != null && seconds > 120 && done > 400) {
      // The longer they have been going, the more it says.
      final weight = math.min(1.0, seconds / 900);
      final own = (done / seconds).clamp(1.0, 38.0);
      speed = own * weight + usual * (1 - weight);
    }
    return Duration(seconds: (left / speed).round());
  }
}

/// Where the family is meeting. One at a time.
class Meetup {
  const Meetup({
    required this.name,
    required this.position,
    required this.at,
    required this.madeBy,
    required this.answers,
  });

  final String name;
  final LatLng position;

  /// Null for as soon as possible.
  final DateTime? at;
  final String? madeBy;

  /// Who is coming, and who can't. Missing: no answer yet.
  final Map<String, bool> answers;

  int get coming => answers.values.where((c) => c).length;
}

/// "Tell us if Sara isn't at school by 7:30."
class ArrivalCheck {
  const ArrivalCheck({
    required this.memberId,
    required this.placeId,
    required this.hour,
    required this.minute,
    required this.days,
    this.id,
  });

  /// Null for one that isn't saved yet.
  final String? id;
  final String memberId;
  final String placeId;
  final int hour;
  final int minute;

  /// As in [DateTime.weekday]: 1 is Monday, 7 is Sunday.
  final Set<int> days;

  String get time => '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
}

class Plans {
  const Plans({this.trips = const [], this.meetup, this.checks = const []});

  factory Plans.of(Map<String, dynamic> json) {
    LatLng point(Map<String, dynamic> row, [String start = '']) => LatLng(
          (row['${start}lat'] as num).toDouble(),
          (row['${start}lng'] as num).toDouble(),
        );
    final meetup = json['meetup'] as Map<String, dynamic>?;
    return Plans(
      trips: [
        for (final row in (json['trips'] as List? ?? const [])
            .cast<Map<String, dynamic>>())
          Trip(
            memberId: row['member_id'] as String,
            name: row['name'] as String,
            to: point(row),
            radius: (row['radius'] as num).toDouble(),
            startedAt: DateTime.parse(row['started_at'] as String).toLocal(),
            from: row['start_lat'] == null ? null : point(row, 'start_'),
          ),
      ],
      meetup: meetup == null
          ? null
          : Meetup(
              name: meetup['name'] as String,
              position: point(meetup),
              at: DateTime.tryParse('${meetup['meet_at']}')?.toLocal(),
              madeBy: meetup['made_by'] as String?,
              answers: {
                for (final MapEntry(:key, :value)
                    in (json['answers'] as Map<String, dynamic>? ?? const {})
                        .entries)
                  key: value as bool,
              },
            ),
      checks: [
        for (final row in (json['checks'] as List? ?? const [])
            .cast<Map<String, dynamic>>())
          ArrivalCheck(
            id: row['id'] as String,
            memberId: row['member_id'] as String,
            placeId: row['place_id'] as String,
            hour: int.parse((row['due'] as String).substring(0, 2)),
            minute: int.parse((row['due'] as String).substring(3, 5)),
            days: {for (final d in row['days'] as List) (d as num).toInt()},
          ),
      ],
    );
  }

  final List<Trip> trips;
  final Meetup? meetup;
  final List<ArrivalCheck> checks;

  Trip? tripOf(String? memberId) {
    for (final trip in trips) {
      if (trip.memberId == memberId) return trip;
    }
    return null;
  }
}

// The day's route -------------------------------------------------------------

class RoutePoint {
  const RoutePoint({
    required this.from,
    required this.until,
    required this.position,
    this.speed,
  });

  final DateTime from;

  /// The last time the person was still there.
  final DateTime until;
  final LatLng position;

  /// In km/h, when the phone knew.
  final int? speed;
}

/// Somewhere the person stayed for a while.
class RouteStop {
  const RouteStop(this.position, this.from, this.until);

  final LatLng position;
  final DateTime from;
  final DateTime until;

  Duration get stay => until.difference(from);
}

/// The way from one stop to the next, before the first, or after the last.
class RouteLeg {
  const RouteLeg(this.from, this.until, this.meters, {required this.byCar});

  final DateTime from;
  final DateTime until;
  final double meters;
  final bool byCar;

  Duration get took => until.difference(from);
}

/// What one day looked like.
class DayRoute {
  DayRoute(this.points) {
    _read();
  }

  static List<RoutePoint> read(List<dynamic> rows) => [
        for (final row in rows.cast<List<dynamic>>())
          RoutePoint(
            from: _time(row[0]),
            until: _time(row[1]),
            position: LatLng(
              (row[2] as num).toDouble(),
              (row[3] as num).toDouble(),
            ),
            speed: (row[4] as num?)?.toInt(),
          ),
      ];

  static DateTime _time(Object? seconds) => DateTime.fromMillisecondsSinceEpoch(
        (seconds! as num).toInt() * 1000,
      );

  static const _stopFor = Duration(minutes: 5);
  static const _stopWithin = 120.0;

  /// Slower than this may be walking or running.
  static const _driving = 25;

  final List<RoutePoint> points;
  final stops = <RouteStop>[];

  /// One more than the stops: what came before the first, between them, and
  /// after the last. Null where there was hardly any way.
  final legs = <RouteLeg?>[];
  double meters = 0;
  Duration driving = Duration.zero;
  int? topSpeed;
  DateTime? topSpeedAt;

  void _read() {
    for (final (i, point) in points.indexed) {
      final speed = point.speed;
      if (speed != null && speed >= _driving && speed > (topSpeed ?? 0)) {
        topSpeed = speed;
        topSpeedAt = point.from;
      }
      if (i == 0) continue;
      final before = points[i - 1];
      final step = _meters(before.position, point.position);
      meters += step;
      final took = point.from.difference(before.until);
      // By distance too, because not every reading comes with a speed. A long
      // silence says nothing about how the person moved.
      final pace = took.inSeconds > 0 ? step / took.inSeconds * 3.6 : 0;
      if (took.inMinutes < 15 &&
          (pace >= _driving || (speed ?? 0) >= _driving)) {
        driving += took;
      }
    }
    // Points close together, for long enough, are one stop.
    final found = <({int first, int last})>[];
    var i = 0;
    while (i < points.length) {
      final start = points[i];
      var end = i;
      while (end + 1 < points.length &&
          _meters(start.position, points[end + 1].position) < _stopWithin) {
        end++;
      }
      if (points[end].until.difference(start.from) >= _stopFor) {
        // GPS wanders off indoors and comes back. That is still one stop, not
        // two at the same place.
        final before = found.lastOrNull;
        if (before != null && _isSame(before, i)) {
          found.last = (first: before.first, last: end);
        } else {
          found.add((first: i, last: end));
        }
        i = end + 1;
      } else {
        i++;
      }
    }
    for (final (:first, :last) in found) {
      stops.add(
        RouteStop(
          _middle(points.sublist(first, last + 1)),
          points[first].from,
          points[last].until,
        ),
      );
    }
    var from = 0;
    for (final (:first, :last) in found) {
      legs.add(_leg(from, first));
      from = last;
    }
    legs.add(_leg(from, points.length - 1));
  }

  bool _isSame(({int first, int last}) before, int next) {
    final was = points[before.last];
    if (_meters(was.position, points[next].position) > _stopWithin * 1.5) {
      return false;
    }
    final gap = points[next].from.difference(was.until);
    if (gap > const Duration(minutes: 20)) return false;
    for (var i = before.last + 1; i < next; i++) {
      if (_meters(was.position, points[i].position) > _stopWithin * 3) {
        return false;
      }
    }
    return true;
  }

  /// Where the person was for most of the time.
  static LatLng _middle(List<RoutePoint> there) {
    var lat = 0.0, lng = 0.0, sum = 0.0;
    for (final p in there) {
      final weight = p.until.difference(p.from).inSeconds + 20.0;
      lat += p.position.latitude * weight;
      lng += p.position.longitude * weight;
      sum += weight;
    }
    return LatLng(lat / sum, lng / sum);
  }

  RouteLeg? _leg(int first, int last) {
    if (last <= first) return null;
    var meters = 0.0;
    var byCar = false;
    for (var i = first + 1; i <= last; i++) {
      final step = _meters(points[i - 1].position, points[i].position);
      final took = points[i].from.difference(points[i - 1].until).inSeconds;
      meters += step;
      byCar = byCar ||
          (points[i].speed ?? 0) >= _driving ||
          took > 0 && took < 900 && step / took * 3.6 >= _driving;
    }
    if (meters < _stopWithin) return null;
    return RouteLeg(
      points[first].until,
      points[last].from,
      meters,
      byCar: byCar,
    );
  }

  /// Where the person was at [time], between the points that are known.
  ({LatLng position, int? speed})? at(DateTime time) {
    if (points.isEmpty) return null;
    if (!time.isAfter(points.first.from)) {
      return (position: points.first.position, speed: null);
    }
    for (final (i, p) in points.indexed) {
      if (!time.isAfter(p.until)) {
        if (!time.isBefore(p.from)) return (position: p.position, speed: p.speed);
        final before = points[i - 1];
        final part = time.difference(before.until).inSeconds /
            math.max(1, p.from.difference(before.until).inSeconds);
        return (
          position: LatLng(
            before.position.latitude +
                (p.position.latitude - before.position.latitude) * part,
            before.position.longitude +
                (p.position.longitude - before.position.longitude) * part,
          ),
          speed: p.speed,
        );
      }
    }
    return (position: points.last.position, speed: null);
  }

  LatLng? get fastestAt {
    for (final p in points) {
      if (p.from == topSpeedAt) return p.position;
    }
    return null;
  }
}
