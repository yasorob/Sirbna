import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/plans.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';
import 'search_screen.dart';

/// Where someone went on a day, for those who turned it on for themselves.
class RouteScreen extends StatefulWidget {
  const RouteScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  static const _keptDays = 7;

  final _map = MapController();
  int _daysAgo = 0;
  DayRoute? _route;
  FamilyError? _error;
  bool _asked = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _read(FamilyStore store) async {
    final ago = _daysAgo;
    setState(() {
      _route = null;
      _error = null;
    });
    final today = store.now;
    try {
      final route = await store.repository.routeOf(
        widget.memberId,
        DateTime(today.year, today.month, today.day - ago),
        DateTime(today.year, today.month, today.day - ago + 1),
      );
      if (!mounted || ago != _daysAgo) return;
      setState(() => _route = route);
      WidgetsBinding.instance.addPostFrameCallback((_) => _frame(route));
    } on FamilyException catch (e) {
      if (mounted && ago == _daysAgo) setState(() => _error = e.error);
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
    final done = await runOrExplain(
      context,
      () => store.repository.setRouteSharing(on),
    );
    if (done && on && mounted) await _read(store);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final member = store.memberById(widget.memberId);
    if (member == null) return const Scaffold();
    if (member.sharesRoute && !_asked) {
      _asked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _read(store);
      });
    }
    return Scaffold(
      body: Column(
        children: [
          BrandHeader(
            title: member.isMe ? s.dayRoute : s.routeOf(member.name),
            canGoBack: true,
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
    final map = _RouteMap(
      map: _map,
      route: route,
      color: lookColor(member.color, store.members.indexOf(member)),
    );
    final details = error != null
        ? _Message(text: s.error(error), onRetry: () => _read(store))
        : route == null
            ? const Center(child: CircularProgressIndicator())
            : route.points.isEmpty
                ? _Message(text: s.routeEmpty)
                : _Details(route: route, store: store);
    final rest = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (var ago = 0; ago < _keptDays; ago++)
                ChoiceChip(
                  label: Text(_dayName(s, store.now, ago)),
                  selected: ago == _daysAgo,
                  showCheckmark: false,
                  onSelected: (_) {
                    _daysAgo = ago;
                    _read(store);
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        details,
        if (member.isMe) ...[
          const SizedBox(height: 14),
          SwitchListTile(
            value: true,
            title: Text(s.shareRoute),
            contentPadding: const EdgeInsets.symmetric(horizontal: 6),
            onChanged: (_) => _share(store, false),
          ),
        ],
      ],
    );
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      children: [
        Expanded(flex: wide ? 3 : 5, child: map),
        Expanded(flex: wide ? 2 : 4, child: rest),
      ],
    );
  }

  static String _dayName(S s, DateTime now, int ago) {
    final day = DateTime(now.year, now.month, now.day - ago);
    return ago < 2 ? s.day(day, now) : '${s.weekday(day.weekday)} ${day.day}/${day.month}';
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({required this.map, required this.route, required this.color});

  final MapController map;
  final DayRoute? route;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final route = this.route;
    // Navy would be lost on the night map.
    final color = this.color == SirbnaColors.navy &&
            Theme.of(context).brightness == Brightness.dark
        ? SirbnaColors.tealLight
        : this.color;
    final points = route?.points ?? const [];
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
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                    ),
                  ),
                for (final (i, stop) in (route?.stops ?? const <RouteStop>[]).indexed)
                  Marker(
                    point: stop.position,
                    width: 30,
                    height: 30,
                    child: StopNumber(i + 1),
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

class StopNumber extends StatelessWidget {
  const StopNumber(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: SirbnaColors.gold,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Text(
          '$number',
          textScaler: TextScaler.noScaling,
          style: const TextStyle(
            color: SirbnaColors.navy,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class _Details extends StatelessWidget {
  const _Details({required this.route, required this.store});

  final DayRoute route;
  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final top = route.topSpeed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 8,
          children: [
            for (final (label, value) in [
              (s.distanceWord, s.km(route.meters)),
              (s.drivingWord, s.duration(route.driving)),
              (s.topSpeedWord, top == null ? '–' : s.kmh(top)),
            ])
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  decoration: BoxDecoration(
                    color: palette.soft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      FittedBox(child: Text(value, style: text.titleMedium)),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (final (i, stop) in route.stops.indexed)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: StopNumber(i + 1),
            title: Text(_name(s, stop.position), style: text.titleMedium),
            subtitle: Text(
              '${clock(stop.from)} – ${clock(stop.until)}',
              style: text.bodySmall,
            ),
            trailing: Text(s.duration(stop.stay), style: text.bodyMedium),
          ),
        Text(s.routeRough, style: text.bodySmall),
      ],
    );
  }

  String _name(S s, LatLng at) {
    for (final place in store.places) {
      if (metersBetween(place.center, at) <= place.radius) return place.name;
    }
    return s.aStop;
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
