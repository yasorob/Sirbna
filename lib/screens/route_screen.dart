import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../data/plans.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/option_row.dart';
import '../widgets/run_or_explain.dart';
import 'place_editor.dart';
import 'search_screen.dart';

/// Where someone went on a day, where they stopped and for how long.
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  static const _keptDays = 30;

  final _map = MapController();
  late String _memberId = widget.memberId;
  int _daysAgo = 0;
  DayRoute? _route;
  FamilyError? _error;

  /// What was read last, and when, so that today keeps up by itself.
  String? _readFor;
  DateTime? _readAt;

  /// The moment of the day that is being looked at. Null for the whole day.
  DateTime? _moment;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  DateTime _start(DateTime now, [int later = 0]) =>
      DateTime(now.year, now.month, now.day - _daysAgo + later);

  Future<void> _read(FamilyStore store, {bool quietly = false}) async {
    final what = _readFor = '$_memberId $_daysAgo';
    _readAt = store.now;
    if (!quietly) {
      setState(() {
        _route = null;
        _error = null;
        _moment = null;
      });
    }
    try {
      final route = await store.repository.routeOf(
        _memberId,
        _start(store.now),
        _start(store.now, 1),
      );
      if (!mounted || what != _readFor) return;
      setState(() {
        _route = route;
        _error = null;
      });
      if (!quietly) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _frame(route));
      }
    } on FamilyException catch (e) {
      if (mounted && what == _readFor && !quietly) {
        setState(() => _error = e.error);
      }
    }
  }

  void _frame(DayRoute route) {
    if (!mounted || route.points.isEmpty) return;
    final spots = [for (final p in route.points) p.position];
    final first = spots.first;
    if (spots.every((p) => metersBetween(first, p) < 80)) {
      _map.move(first, 16);
    } else {
      _map.fitCamera(
        CameraFit.coordinates(
          coordinates: spots,
          padding: const EdgeInsets.all(44),
          maxZoom: 17,
        ),
      );
    }
  }

  Future<void> _share(FamilyStore store, bool on) async {
    final s = S.of(context);
    if (!on &&
        !await askFirst(
          context,
          title: s.stopRouteQuestion,
          note: s.stopRouteNote,
          yes: s.stopRoute,
        )) {
      return;
    }
    if (!mounted) return;
    AppScope.read(context).routeTold = true;
    final done = await runOrExplain(
      context,
      () => store.repository.setRouteSharing(on),
    );
    if (done && on && mounted) await _read(store);
  }

  void _goTo(FamilyStore store, int daysAgo) {
    _daysAgo = daysAgo.clamp(0, _keptDays - 1);
    _read(store);
  }

  Future<void> _pickDay(FamilyStore store) async {
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
    final day = await showDatePicker(
      context: context,
      initialDate: _start(now),
      firstDate: DateTime(now.year, now.month, now.day - _keptDays + 1),
      lastDate: today,
    );
    if (day == null || !mounted) return;
    _goTo(store, (today.difference(day).inHours / 24).round());
  }

  Future<void> _openStop(FamilyStore store, RouteStop stop) async {
    _map.move(stop.position, 17);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StopSheet(stop: stop, store: store),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final member = store.memberById(_memberId);
    if (member == null) return const Scaffold();
    final what = '$_memberId $_daysAgo';
    final isOld = _daysAgo == 0 &&
        _route != null &&
        (member.updatedAt?.isAfter(_readAt!) ?? false) &&
        store.now.difference(_readAt!).inSeconds > 45;
    if (member.sharesRoute && (_readFor != what || isOld)) {
      final quietly = _readFor == what;
      // Said now, so that the next build doesn't ask again.
      _readFor = what;
      _readAt = store.now;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _read(store, quietly: quietly);
      });
    }
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: member.isMe ? s.dayRoute : s.routeOf(member.name),
            canGoBack: true,
          ),
          if (store.members.length > 1)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _People(
                store: store,
                picked: _memberId,
                onPick: (id) => setState(() {
                  _memberId = id;
                  _route = null;
                  _error = null;
                  _moment = null;
                }),
              ),
            ),
          Expanded(
            child: member.sharesRoute
                ? _day(store, s, member)
                : _off(store, s, member),
          ),
        ],
      ),
    );
  }

  Widget _off(FamilyStore store, S s, Member member) => Narrow(
        width: 460,
        child: SpreadColumn(
          children: [
            EmptyFlight(text: ''),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Text(
                member.isMe ? s.routeOffer : s.routeOffFor(member.name),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            if (member.isMe)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _share(store, true),
                    icon: const Icon(Icons.route_rounded),
                    label: Text(s.shareRoute),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _day(FamilyStore store, S s, Member member) {
    final route = _route;
    final error = _error;
    final wide = isWide(context);
    final moment = _moment;
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(wide ? 0 : 28),
      child: _RouteMap(
        map: _map,
        route: route,
        color: lookColor(member.color, store.members.indexOf(member)),
        seen: moment == null ? null : route?.at(moment)?.position,
        onStop: (stop) => _openStop(store, stop),
      ),
    );
    final details = error != null
        ? _Message(text: s.error(error), onRetry: () => _read(store))
        : route == null
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            : route.points.isEmpty
                ? _Message(text: s.routeEmpty)
                : _Details(
                    key: ValueKey('$_memberId $_daysAgo'),
                    route: route,
                    store: store,
                    moment: moment,
                    onMoment: (at) {
                      setState(() => _moment = at);
                      final spot = route.at(at)?.position;
                      if (spot != null &&
                          !_map.camera.visibleBounds.contains(spot)) {
                        _map.move(spot, _map.camera.zoom);
                      }
                    },
                    onStop: (stop) => _openStop(store, stop),
                    onFastest: route.fastestAt == null
                        ? null
                        : () => _map.move(route.fastestAt!, 16),
                  );
    final rest = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _DayBar(
          label: _dayName(s, store.now, _daysAgo),
          onBefore: _daysAgo < _keptDays - 1
              ? () => _goTo(store, _daysAgo + 1)
              : null,
          onAfter: _daysAgo > 0 ? () => _goTo(store, _daysAgo - 1) : null,
          onPick: () => _pickDay(store),
        ),
        const SizedBox(height: 8),
        details,
        if (member.isMe) ...[
          const SizedBox(height: 16),
          Raised(
            child: SwitchListTile(
              value: true,
              title: Text(s.shareRoute),
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              onChanged: (_) => _share(store, false),
            ),
          ),
        ],
      ],
    );
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      children: [
        Expanded(
          flex: wide ? 3 : 4,
          child: wide
              ? map
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: map,
                ),
        ),
        Expanded(flex: wide ? 2 : 5, child: rest),
      ],
    );
  }

  static String _dayName(S s, DateTime now, int ago) {
    final day = DateTime(now.year, now.month, now.day - ago);
    return ago < 2 ? s.day(day, now) : '${s.weekday(day.weekday)} ${day.day}/${day.month}';
  }
}

/// Whose day it is.
class _People extends StatelessWidget {
  const _People({
    required this.store,
    required this.picked,
    required this.onPick,
  });

  final FamilyStore store;
  final String picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Row(
        spacing: 8,
        children: [
          for (final (i, m) in store.members.indexed)
            ChoiceChip(
              avatar: MemberAvatar(
                member: m,
                color: lookColor(m.color, i),
                radius: 12,
              ),
              label: Text(m.isMe ? s.me : m.name),
              selected: m.id == picked,
              showCheckmark: false,
              onSelected: (_) => onPick(m.id),
            ),
        ],
      ),
    );
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.label,
    required this.onBefore,
    required this.onAfter,
    required this.onPick,
  });

  final String label;
  final VoidCallback? onBefore;
  final VoidCallback? onAfter;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    return Row(
      children: [
        IconButton(
          tooltip: s.dayBefore,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: onBefore,
        ),
        Expanded(
          child: Tooltip(
            message: s.pickDay,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: palette.ink),
              onPressed: onPick,
              icon: Icon(
                Icons.calendar_today_rounded,
                size: 18,
                color: palette.accent,
              ),
              label: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: s.dayAfter,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: onAfter,
        ),
      ],
    );
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({
    required this.map,
    required this.route,
    required this.color,
    required this.seen,
    required this.onStop,
  });

  final MapController map;
  final DayRoute? route;
  final Color color;

  /// Where the person was at the moment that is being looked at.
  final LatLng? seen;
  final ValueChanged<RouteStop> onStop;

  /// Coming back to a place puts both numbers on one mark, not one over the
  /// other.
  List<(RouteStop, String)> _marks() {
    final marks = <(RouteStop, List<int>)>[];
    for (final (i, stop) in (route?.stops ?? const <RouteStop>[]).indexed) {
      final at = marks.indexWhere(
        (m) => metersBetween(m.$1.position, stop.position) < 150,
      );
      if (at < 0) {
        marks.add((stop, [i + 1]));
      } else {
        marks[at].$2.add(i + 1);
      }
    }
    return [
      for (final (stop, numbers) in marks)
        (
          stop,
          numbers.length > 3
              ? '${numbers.take(2).join('·')}…'
              : numbers.join('·'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final route = this.route;
    // Navy would be lost on the night map.
    final color = this.color == SirbnaColors.navy &&
            Theme.of(context).brightness == Brightness.dark
        ? SirbnaColors.tealLight
        : this.color;
    final points = route?.points ?? const [];
    final seen = this.seen;
    return Stack(
      children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: defaultCenter,
            initialZoom: 11,
            maxZoom: maxMapZoom,
            backgroundColor: context.palette.map,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          ),
          children: [
            const BrandTiles(),
            if (points.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [for (final p in points) p.position],
                    color: color,
                    strokeWidth: 5,
                    borderColor: Colors.white,
                    borderStrokeWidth: 2,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (points.isNotEmpty)
                  Marker(
                    point: points.last.position,
                    width: 22,
                    height: 22,
                    child: _Dot(color: color),
                  ),
                for (final (stop, label) in _marks())
                  Marker(
                    point: stop.position,
                    width: 18 + 12.0 * label.length.clamp(1, 5),
                    height: 30,
                    child: GestureDetector(
                      onTap: () => onStop(stop),
                      child: StopNumber(label),
                    ),
                  ),
                if (seen != null)
                  Marker(
                    point: seen,
                    width: 34,
                    height: 34,
                    child: _Dot(color: SirbnaColors.tealDark),
                  ),
              ],
            ),
          ],
        ),
        const PositionedDirectional(bottom: 0, end: 0, child: MapCredit()),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x4012304A), blurRadius: 6)],
        ),
      );
}

class StopNumber extends StatelessWidget {
  const StopNumber(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: SirbnaColors.gold,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Text(
          label,
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          style: const TextStyle(
            color: SirbnaColors.navy,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

/// The family's own name for a spot, if it lies in one of their places.
Place? _placeAt(FamilyStore store, LatLng at) {
  for (final place in store.places) {
    if (metersBetween(place.center, at) <= place.radius) return place;
  }
  return null;
}

String _words(FoundPlace? found) => [found?.name ?? '', found?.address ?? '']
    .where((part) => part.isNotEmpty)
    .join(' · ');

class _Details extends StatefulWidget {
  const _Details({
    super.key,
    required this.route,
    required this.store,
    required this.moment,
    required this.onMoment,
    required this.onStop,
    required this.onFastest,
  });

  final DayRoute route;
  final FamilyStore store;
  final DateTime? moment;
  final ValueChanged<DateTime> onMoment;
  final ValueChanged<RouteStop> onStop;
  final VoidCallback? onFastest;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  /// What the map calls the stops that aren't one of the family's places, by
  /// where they are.
  final _names = <String, String>{};
  bool _looking = false;

  static String _key(LatLng at) =>
      '${at.latitude.toStringAsFixed(4)} ${at.longitude.toStringAsFixed(4)}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(_Details old) {
    super.didUpdateWidget(old);
    if (old.route != widget.route) _look();
  }

  /// One after the other, to go easy on a free service.
  Future<void> _look() async {
    if (_looking) return;
    _looking = true;
    final english = S.of(context).en;
    try {
      for (final stop in widget.route.stops) {
        final key = _key(stop.position);
        if (_names.containsKey(key) ||
            _placeAt(widget.store, stop.position) != null) {
          continue;
        }
        final found =
            await PlaceSearch.shared.at(stop.position, english: english);
        if (!mounted) return;
        setState(() => _names[key] = _words(found));
      }
    } on SearchFailed {
      // The stop is still on the map, with its times.
    } finally {
      _looking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final route = widget.route;
    final top = route.topSpeed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            for (final (label, value, onTap) in [
              (s.distanceWord, s.km(route.meters), null),
              (s.drivingWord, s.duration(route.driving), null),
              (
                s.topSpeedWord,
                top == null ? '–' : s.kmh(top),
                widget.onFastest,
              ),
            ])
              Expanded(
                child: Material(
                  color: palette.soft,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 6,
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            child: Text(value, style: text.titleMedium),
                          ),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (route.points.length > 1) _slider(s, text),
        if (route.stops.isNotEmpty) ...[
          const SizedBox(height: 12),
          GroupTitle(s.stopsCount(route.stops.length)),
          Raised(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _leg(s, text, palette, route.legs.first),
                for (final (i, stop) in route.stops.indexed) ...[
                  _stop(s, text, i, stop),
                  _leg(s, text, palette, route.legs[i + 1]),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(s.routeRough, style: text.bodySmall),
      ],
    );
  }

  Widget _slider(S s, TextTheme text) {
    final first = widget.route.points.first.from;
    final last = widget.route.points.last.until;
    final whole = last.difference(first).inSeconds.toDouble();
    if (whole < 60) return const SizedBox.shrink();
    final moment = widget.moment;
    final speed = moment == null ? null : widget.route.at(moment)?.speed;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Text(
            moment == null
                ? s.playDay
                : [
                    clock(moment),
                    if (speed != null && speed > 3) s.kmh(speed),
                  ].join(' · '),
            style: moment == null ? text.bodySmall : text.titleMedium,
          ),
          Slider(
            value: moment == null
                ? whole
                : moment
                    .difference(first)
                    .inSeconds
                    .toDouble()
                    .clamp(0, whole),
            max: whole,
            semanticFormatterCallback: (v) =>
                clock(first.add(Duration(seconds: v.round()))),
            onChanged: (v) =>
                widget.onMoment(first.add(Duration(seconds: v.round()))),
          ),
        ],
      ),
    );
  }

  Widget _stop(S s, TextTheme text, int i, RouteStop stop) {
    final place = _placeAt(widget.store, stop.position);
    final found = _names[_key(stop.position)] ?? '';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: SizedBox.square(dimension: 30, child: StopNumber('${i + 1}')),
      title: Text(
        place?.name ?? (found.isEmpty ? s.aStop : found),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: text.titleMedium?.copyWith(fontSize: 16),
      ),
      subtitle: Text(
        '${clock(stop.from)} – ${clock(stop.until)}',
        style: text.bodySmall,
      ),
      trailing: Text(s.duration(stop.stay), style: text.bodyMedium),
      onTap: () => widget.onStop(stop),
    );
  }

  /// How they got to the next one.
  Widget _leg(S s, TextTheme text, Palette palette, RouteLeg? leg) => leg == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 2, 14, 2),
          child: Row(
            children: [
              Icon(
                leg.byCar
                    ? Icons.directions_car_rounded
                    : Icons.directions_walk_rounded,
                size: 18,
                color: palette.muted,
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Text(
                  '${leg.byCar ? s.byCar : s.onFoot} · '
                  '${s.km(leg.meters)} · ${s.duration(leg.took)}',
                  style: text.bodySmall,
                ),
              ),
            ],
          ),
        );
}

/// Exactly where someone stopped, and what to do with the spot.
class _StopSheet extends StatefulWidget {
  const _StopSheet({required this.stop, required this.store});

  final RouteStop stop;
  final FamilyStore store;

  @override
  State<_StopSheet> createState() => _StopSheetState();
}

class _StopSheetState extends State<_StopSheet> {
  String? _address;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_address == null) _look();
  }

  Future<void> _look() async {
    final s = S.of(context);
    _address = '';
    String address;
    try {
      address = _words(
        await PlaceSearch.shared.at(widget.stop.position, english: s.en),
      );
      if (address.isEmpty) address = s.noAddress;
    } on SearchFailed {
      address = s.searchFailed;
    }
    if (mounted) setState(() => _address = address);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final stop = widget.stop;
    final place = _placeAt(widget.store, stop.position);
    final address = _address ?? '';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place?.name ?? s.aStop, style: text.titleLarge),
            const SizedBox(height: 4),
            Text(
              '${clock(stop.from)} – ${clock(stop.until)} · '
              '${s.duration(stop.stay)}',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 4),
            Text(address.isEmpty ? '…' : address, style: text.bodyMedium),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => openLink(context, directionsLink(stop.position)),
              icon: const Icon(Icons.directions_rounded),
              label: Text(s.directions),
            ),
            if (place == null && widget.store.can(Right.places)) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => PlaceEditor(
                      place: Place(id: '', name: '', center: stop.position),
                    ),
                  ),
                ),
                icon: const Icon(Icons.bookmark_add_rounded),
                label: Text(s.addPlace),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                child: Text(S.of(context).tryAgain),
              ),
          ],
        ),
      );
}
