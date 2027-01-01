import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/bird.dart';
import '../brand/looks.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/location_service.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../data/plans.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/layout.dart';
import '../widgets/member_layer.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/motion.dart';
import 'always_on_screen.dart';
import 'ask_sheet.dart';
import 'map_cards.dart';
import 'member_sheet.dart';
import 'more_sheet.dart';
import 'plan_sheets.dart';
import 'search_screen.dart';
import 'sos_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.onExpand, this.covered});

  /// Told when the map takes the whole screen, or gives it back.
  final ValueChanged<bool>? onExpand;

  /// How much of it the places lie over, while they do.
  final double? covered;

  @override
  State<MapScreen> createState() => MapScreenState();
}

/// Public so that the chat can show a sent location here.
class MapScreenState extends State<MapScreen> {
  /// The family's places lie over it, and it only shows where they are.
  bool get _isBehind => widget.covered != null;

  @override
  void didUpdateWidget(MapScreen old) {
    super.didUpdateWidget(old);
    if ((old.covered == null) == (widget.covered == null)) return;
    if (_isBehind) {
      _spot = null;
      _forget();
    }
    final store = StoreScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_centered) return;
      if (_isBehind && store.places.isNotEmpty) {
        _fit([for (final place in store.places) place.center]);
      } else if (_sawAll) {
        _showEveryone(store);
      }
    });
  }

  final _map = MapController();
  final _bottom = GlobalKey();

  /// Keeps the map where it is when the phone is turned.
  final _area = GlobalKey();
  bool? _wasWide;
  bool _asking = false;
  bool _centered = false;

  /// A spot that isn't a person: found, held down on, or sent in the chat.
  FoundPlace? _spot;

  /// The kind of places being shown, where they were looked for, and which
  /// there are. Null places means still looking.
  Nearby? _kind;
  LatLng? _lookedAt;

  /// The person or the pin that places are looked for around. Around everyone
  /// at once there may be nothing but the desert between two cities.
  String? _nearId;
  FoundPlace? _pin;
  ({List<FoundPlace> places, bool failed})? _found;

  /// The map was moved away from where the places were looked for.
  bool _movedOn = false;

  bool _expanded = false;

  /// The family's sheet is pulled up.
  bool _detailed = false;

  /// The map last went to everyone, so that the button offers me, and back.
  bool _sawAll = true;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _ask(FamilyStore store) async {
    setState(() => _asking = true);
    final sent = await runOrExplain(context, store.ask);
    if (!mounted) return;
    setState(() => _asking = false);
    if (sent) await showAskSheet(context);
  }

  List<LatLng> _spots(FamilyStore store) => [
        for (final m in store.members)
          if (m.isMe ? store.myPosition ?? m.position : m.position
              case final position?)
            position,
      ];

  /// How much of the map lies under the sheet. The buttons above it stand at
  /// the side, where no one is put.
  double get _covered => _bottom.currentContext?.size?.height ?? 0;

  void _moveTo(LatLng position, double zoom) => _map.move(
        position,
        zoom,
        offset: Offset(0, -_covered / 2 + (isShort(context) ? 40 : 70)),
      );

  void _showAfterLayout(LatLng position, double zoom) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _moveTo(position, zoom);
      });

  void showSpot(FoundPlace spot, {double zoom = 17}) {
    setState(() {
      _spot = spot;
      _sawAll = false;
    });
    _showAfterLayout(spot.position, zoom);
  }

  // The whole screen ----------------------------------------------------------

  void expand(bool on) {
    if (on == _expanded) return;
    setState(() {
      _expanded = on;
      _detailed = false;
      if (!on && _spot == null && _kind == null) _sawAll = true;
    });
    widget.onExpand?.call(on);
    if (!on && _spot == null && _kind == null) {
      // The family's sheet is back, and may lie over someone.
      final store = StoreScope.read(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEveryone(store);
      });
    }
  }

  // Finding things ------------------------------------------------------------

  Future<void> _search() async {
    final picked = await Navigator.of(context).push(
      MaterialPageRoute<Object>(
        builder: (_) => SearchScreen(near: _map.camera.center),
      ),
    );
    if (!mounted) return;
    switch (picked) {
      case final Member member:
        showMember(member.id);
      case final FoundPlace place:
        setState(_forget);
        showSpot(place);
    }
  }

  void _forget() {
    _kind = null;
    _found = null;
    _nearId = null;
    _pin = null;
  }

  LatLng? _positionOf(FamilyStore store, String? memberId) {
    final member = store.memberById(memberId);
    return member != null && member.isMe
        ? store.myPosition ?? member.position
        : member?.position;
  }

  /// What is around this person.
  void showNear(String memberId, Nearby kind) {
    final at = _positionOf(StoreScope.read(context), memberId);
    if (at == null) return;
    setState(() {
      _pin = null;
      _nearId = memberId;
      _sawAll = false;
    });
    _look(kind, at: at);
  }

  /// Around the pin or the person, or [at] another spot.
  Future<void> _look(Nearby kind, {LatLng? at, bool stay = false}) async {
    at ??= _pin?.position ??
        _positionOf(StoreScope.read(context), _nearId) ??
        _map.camera.center;
    if (!stay) _showAfterLayout(at, 15);
    setState(() {
      _spot = null;
      _kind = kind;
      _lookedAt = at;
      _found = null;
      _movedOn = false;
    });
    var places = const <FoundPlace>[];
    var failed = false;
    try {
      places = await PlaceSearch.shared
          .nearby(kind, at, english: S.of(context).en);
    } on SearchFailed {
      failed = true;
    }
    // Closed, or looking for something else by now.
    if (!mounted || _kind != kind || _lookedAt != at) return;
    final from = at;
    final sorted = [...places]..sort(
        (a, b) => metersBetween(from, a.position)
            .compareTo(metersBetween(from, b.position)),
      );
    setState(() => _found = (places: sorted, failed: failed));
    if (sorted.isEmpty || stay) return;
    final middle = at;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _fit([middle, for (final place in sorted.take(6)) place.position]);
      }
    });
  }

  void _closeFinds() => setState(() {
        // From one of many back to the many.
        if (_spot != null && _kind != null) {
          _spot = null;
        } else {
          // And from the many back to the pin they are around.
          _spot = _kind == null ? null : _pin;
          if (_kind == null) _nearId = null;
          _kind = null;
          _found = null;
          _pin = null;
        }
      });

  void _closeAll() => setState(() {
        _spot = null;
        _forget();
      });

  /// Press and hold: what is here?
  Future<void> _hold(LatLng point) async {
    final english = S.of(context).en;
    final held = FoundPlace(name: '', position: point);
    setState(() {
      _forget();
      _spot = held;
    });
    try {
      final here = await PlaceSearch.shared.at(point, english: english);
      if (!mounted || _spot != held || here == null) return;
      setState(
        () => _spot = FoundPlace(
          name: here.name,
          address: here.address,
          position: point,
          icon: here.icon,
        ),
      );
    } on SearchFailed {
      // The point itself is still good for directions, or to save.
    }
  }

  void _onMoved(MapCamera camera, bool byHand) {
    final at = _lookedAt;
    if (!byHand || _kind == null || at == null || _found == null) return;
    // From far away there is no one spot to look around.
    final away = camera.zoom >= 12 && metersBetween(at, camera.center) > 700;
    if (away != _movedOn) setState(() => _movedOn = away);
  }

  /// Pulls the family's sheet up or down, and keeps everyone in view.
  Future<void> _showDetails(FamilyStore store, bool on) async {
    if (on == _detailed) return;
    setState(() => _detailed = on);
    // The sheet has to be there first, to know how much it covers.
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (mounted && _detailed == on && _sawAll && !_expanded) {
      _showEveryone(store);
    }
  }

  String? _nearName(S s, FamilyStore store) {
    final member = store.memberById(_nearId);
    if (member != null) return member.isMe ? s.nearMe : s.nearWhom(member.name);
    final pin = _pin;
    if (pin == null) return null;
    return s.nearWhom(pin.name.isEmpty ? s.thisSpot : pin.name);
  }

  void _showMe(FamilyStore store) {
    setState(() {
      _spot = null;
      _forget();
      _nearId = store.me?.id;
    });
    final position = store.myPosition ?? store.me?.position;
    if (position == null) {
      unawaited(store.fixLocation());
    } else {
      _moveTo(position, 17);
    }
  }

  /// Everything about a person, with the map behind it showing where they are.
  Future<void> meet(String memberId) async {
    final store = StoreScope.read(context);
    final position = _positionOf(store, memberId);
    final wasAll = _sawAll && _spot == null && _kind == null;
    if (position != null && !isWide(context)) {
      final height = _map.camera.nonRotatedSize.height;
      _map.move(
        position,
        math.max(_map.camera.zoom, 15),
        offset: Offset(0, -height * 0.3),
      );
    }
    await showMemberSheet(context, memberId, overMap: !isWide(context));
    if (mounted && wasAll && _sawAll && _spot == null && _kind == null) {
      _showEveryone(store);
    }
  }

  void showMember(String memberId) {
    final store = StoreScope.read(context);
    final member = store.memberById(memberId);
    final position = member == null
        ? null
        : member.isMe
            ? store.myPosition ?? member.position
            : member.position;
    if (position == null) return;
    setState(() {
      _spot = null;
      _forget();
      _nearId = memberId;
      _sawAll = false;
    });
    _showAfterLayout(position, 17);
  }

  void _showEveryone(FamilyStore store) => _fit([
        ..._spots(store),
        if (store.plans.meetup case final meetup?) meetup.position,
      ]);

  /// The person and where they are going, both in view.
  void _showTrip(FamilyStore store, Trip trip) {
    _closeAll();
    final member = store.memberById(trip.memberId);
    final at = member == null
        ? null
        : member.isMe
            ? store.myPosition ?? member.position
            : member.position;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fit([if (at != null) at, trip.to]);
    });
    if (member?.isMe ?? false) showMemberSheet(context, trip.memberId);
  }

  void _fit(List<LatLng> spots) {
    if (spots.isEmpty) return;
    const distance = Distance();
    final together = spots.every(
      (p) => distance.as(LengthUnit.Meter, spots.first, p) < 60,
    );
    if (together) {
      _moveTo(spots.first, 17);
      return;
    }
    // The kinds of places take a row of their own.
    final top = _isBehind ? 110.0 : (isShort(context) ? 160.0 : 200.0) +
        (_kind != null || _nearId != null ? 40 : 0) +
        (PlanChips.isEmpty(StoreScope.read(context)) ? 0 : 42);
    // However tall the sheet is, some of the map has to be left.
    final most = math.max(
      0.0,
      _map.camera.nonRotatedSize.height - top - 60,
    );
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: spots,
        padding: EdgeInsetsDirectional.fromSTEB(
          // Clear of the buttons, and with room for a name.
          _isTight(context) ? 75 : 105,
          top,
          75,
          math.min(_covered + (_isTight(context) ? 90 : 78), most),
        ).resolve(Directionality.of(context)),
        maxZoom: 17,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (store.members.isEmpty) return _Waiting(store: store);
    if (!_centered && _spots(store).isNotEmpty) {
      _centered = true;
      // The map can only be moved once it is on the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEveryone(store);
      });
    }
    final s = S.of(context);
    final wide = isWide(context);
    if (_wasWide != null &&
        _wasWide != wide &&
        _spot == null &&
        _kind == null) {
      // Turned: the free part of the map is a different one now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEveryone(store);
      });
    }
    _wasWide = wide;
    final spot = _spot;
    final kind = _kind;
    final finding = spot != null || kind != null;
    final covered = widget.covered;
    final sheet = covered != null
        ? SizedBox(height: covered)
        : spot != null
        ? SpotCard(
            spot: spot,
            isSide: wide,
            onClose: _closeFinds,
            // One of the places found is not where to look from.
            onNearby: kind != null
                ? null
                : (each) {
                    setState(() {
                      _nearId = null;
                      _pin = spot;
                    });
                    _look(each);
                  },
          )
        : kind != null
            ? NearbyCard(
                kind: kind,
                near: _nearName(s, store),
                from: _lookedAt,
                found: _found,
                isSide: wide,
                onPick: showSpot,
                onRetry: () => _look(kind),
                onClose: _closeFinds,
              )
            : _expanded
                ? FamilyStrip(store: store, onPick: showMember)
                : _FamilySheet(
                    store: store,
                    asking: _asking,
                    detailed: _detailed,
                    onDetailed: (on) => _showDetails(store, on),
                    onAsk: () => _ask(store),
                    onExpand: () => expand(true),
                    isSide: wide,
                  );
    // The strip belongs on the map, also on a wide screen.
    final beside = wide && (finding || !_expanded);
    final map = Stack(
      key: _area,
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: defaultCenter,
              initialZoom: 12,
              maxZoom: maxMapZoom,
              backgroundColor: context.palette.map,
              onPositionChanged: _onMoved,
              onLongPress: (_, point) => _isBehind ? null : _hold(point),
              onTap: (_, __) {
                if (_isBehind) return;
                if (_spot != null) {
                  _closeFinds();
                } else if (_kind == null && !wide) {
                  // Only the map, and everything back with the next tap.
                  if (_nearId != null) setState(() => _nearId = null);
                  expand(!_expanded);
                }
              },
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              const BrandTiles(),
              CircleLayer(
                circles: [
                  for (final p in store.places)
                    CircleMarker(
                      point: p.center,
                      radius: p.radius,
                      useRadiusInMeter: true,
                      color: _placeColor(p).withValues(alpha: 0.15),
                      borderColor: _placeColor(p).withValues(alpha: 0.7),
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
              _PlaceLayer(places: store.places),
              if (_found case (:final places, failed: _)?)
                MarkerLayer(
                  markers: [
                    // The closest last, so that it lies on top.
                    for (final place in places.reversed)
                      if (place.position != spot?.position)
                        Marker(
                          point: place.position,
                          width: 40,
                          height: 40,
                          child: _FoundDot(
                            icon: foundIcon(kind?.icon ?? place.icon),
                            label: place.name,
                            onTap: () => showSpot(
                              place,
                              zoom: _map.camera.zoom.clamp(15, 18),
                            ),
                          ),
                        ),
                  ],
                ),
              if (spot ?? _pin case final spot?)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: spot.position,
                      width: MemberPin.width,
                      height: MemberPin.height,
                      child: MemberPin(
                        mark: Icon(
                          foundIcon(spot.icon),
                          color: Colors.white,
                          size: 26,
                        ),
                        label: spot.name.isEmpty
                            ? S.of(context).thisSpot
                            : spot.name,
                        color: SirbnaColors.slate,
                      ),
                    ),
                  ],
                ),
              _PlanLayer(plans: store.plans),
              MemberLayer(
                store: store,
                onTap: (members) {
                  if (members.length == 1) {
                    meet(members.single.id);
                  } else {
                    showPeopleSheet(context, members);
                  }
                },
              ),
            ],
          ),
        ),
        if (!_isBehind)
        SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: _SearchBar(onTap: _search),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const _SosButton(),
                  ],
                ),
              ),
              // Only around someone, or around a pin.
              if (spot == null && (kind != null || _nearId != null))
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Row(
                    spacing: 8,
                    children: [
                      for (final each in Nearby.values)
                        NearbyChip(
                          kind: each,
                          isOn: each == kind,
                          onTap: () => each == kind ? _closeFinds() : _look(each),
                        ),
                    ],
                  ),
                ),
              if (!PlanChips.isEmpty(store))
                PlanChips(store: store, onTrip: (trip) => _showTrip(store, trip)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: kind != null && _movedOn && spot == null
                    ? _LookHere(
                        onTap: () {
                          setState(() {
                            _nearId = null;
                            _pin = null;
                          });
                          _look(kind, at: _map.camera.center, stay: true);
                        },
                      )
                    // Nothing is said while all is well.
                    : spot != null && _isTight(context) ||
                            _isFine(store) &&
                                (_isTight(context) ||
                                    store.myPosition != null &&
                                        AppScope.watchOf(context)
                                            .missing
                                            .isEmpty)
                        ? const SizedBox.shrink()
                        : ListenableBuilder(
                            listenable: AppScope.watchOf(context),
                            builder: (context, _) => _Status(store: store),
                          ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Flex(
                      direction: _isTight(context)
                          ? Axis.horizontal
                          : Axis.vertical,
                      spacing: 8,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_expanded || wide)
                          _MapButton(
                            tooltip: _expanded ? s.shrinkMap : s.expandMap,
                            icon: _expanded
                                ? Icons.fullscreen_exit_rounded
                                : Icons.fullscreen_rounded,
                            onTap: () => expand(!_expanded),
                          ),
                        // One button that offers the other view.
                        if (_isBehind)
                          const SizedBox.shrink()
                        else if (_expanded || _sawAll || store.members.length == 1)
                          _MapButton(
                            tooltip: s.showMe,
                            icon: Icons.my_location_rounded,
                            onTap: () {
                              setState(() => _sawAll = false);
                              _showMe(store);
                            },
                          ),
                        if (!_isBehind && store.members.length > 1 &&
                            (_expanded || !_sawAll))
                          _MapButton(
                            tooltip: s.showEveryone,
                            icon: Icons.groups_rounded,
                            onTap: () {
                              _sawAll = true;
                              _closeAll();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _showEveryone(store);
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  const Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: MapCredit(),
                    ),
                  ),
                ],
              ),
              if (!beside) KeyedSubtree(key: _bottom, child: sheet),
            ],
          ),
        ),
      ],
    );
    if (!beside) return map;
    return Row(
      children: [
        SizedBox(
          width: (MediaQuery.sizeOf(context).width * 0.36).clamp(250, 380),
          child: sheet,
        ),
        Expanded(child: map),
      ],
    );
  }
}

bool _isFine(FamilyStore store) =>
    store.mySos == null &&
    store.connected &&
    store.locationAccess == LocationAccess.granted &&
    !(store.me?.isPausedAt(store.now) ?? false);

/// Too low, or with letters too large, for a column of buttons.
bool _isTight(BuildContext context) =>
    isShort(context) || MediaQuery.textScalerOf(context).scale(10) > 12.5;

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      elevation: 3,
      shadowColor: const Color(0x6612304A),
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: SizedBox(
          height: 54,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(Icons.search_rounded, color: palette.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  S.of(context).searchMap,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: palette.muted),
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _LookHere extends StatelessWidget {
  const _LookHere({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 18),
        ),
        onPressed: onTap,
        icon: const Icon(Icons.refresh_rounded, size: 20),
        label: Text(S.of(context).searchHere),
      );
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          child: Material(
            color: context.palette.surface,
            elevation: 2,
            shadowColor: const Color(0x6612304A),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 46,
                child: Icon(icon, color: context.palette.ink),
              ),
            ),
          ),
        ),
      );
}

/// Something found nearby. Smaller than a person, who matters more here.
class _FoundDot extends StatelessWidget {
  const _FoundDot({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: SirbnaColors.gold,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: const [
                  BoxShadow(color: Color(0x4012304A), blurRadius: 5),
                ],
              ),
              child: Icon(icon, size: 17, color: SirbnaColors.navy),
            ),
          ),
        ),
      );
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: store.connected
          ? const CircularProgressIndicator()
          : Padding(
              padding: const EdgeInsets.all(32),
              child: OutlinedButton(
                onPressed: store.refresh,
                child: Text(S.of(context).error(FamilyError.offline)),
              ),
            ),
    );
  }
}

class _SosButton extends StatelessWidget {
  const _SosButton();

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 56,
      child: FloatingActionButton(
        heroTag: 'sos',
        tooltip: S.of(context).sosButton,
        elevation: 3,
        shape: const CircleBorder(
          side: BorderSide(color: Colors.white, width: 3),
        ),
        backgroundColor: SirbnaColors.fazaa,
        foregroundColor: Colors.white,
        onPressed: () => openSos(context),
        child: const Icon(Icons.campaign_rounded, size: 30),
      ),
    );
  }
}

/// Says in a few words whether the family can see me, or what is in the way.
class _Status extends StatelessWidget {
  const _Status({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final problem = switch (store.locationAccess) {
      LocationAccess.denied => s.allowLocation,
      LocationAccess.blocked => s.locationBlocked,
      LocationAccess.serviceOff => s.locationOff,
      _ => null,
    };
    final paused = store.me?.isPausedAt(store.now) ?? false;
    final (text, color, icon, onTap) = store.mySos != null
        ? (
            s.sosRunning,
            SirbnaColors.fazaa,
            Icons.campaign_rounded,
            () => openSos(context),
          )
        : problem != null
            ? (
                problem,
                palette.ink,
                Icons.location_off_rounded,
                () {
                  store.fixLocation();
                },
              )
            : !store.connected
                ? (
                    s.stale,
                    palette.ink,
                    Icons.cloud_off_rounded,
                    () {
                      store.refresh();
                    },
                  )
                : paused
                    ? (
                        s.paused,
                        palette.muted,
                        Icons.pause_rounded,
                        null,
                      )
                    : store.myPosition == null
                        ? (
                            s.searching,
                            palette.muted,
                            Icons.my_location_rounded,
                            null,
                          )
                        : AppScope.watchOf(context).missing.isNotEmpty
                            ? (
                                s.finishAlwaysOn,
                                palette.ink,
                                Icons.shield_moon_rounded,
                                () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const AlwaysOnScreen(),
                                    ),
                                  );
                                },
                              )
                            : (
                                s.visible,
                                palette.accent,
                                Icons.check_circle_rounded,
                                null,
                              );
    return Material(
      color: store.mySos != null ? SirbnaColors.fazaa : palette.surface,
      elevation: 2,
      shadowColor: const Color(0x6612304A),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: store.mySos != null ? Colors.white : color,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: store.mySos != null ? Colors.white : color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The family at a glance, and the one thing most come here for. Pulling it up
/// shows more about each person, and pulling it down leaves only the map.
class _FamilySheet extends StatefulWidget {
  const _FamilySheet({
    required this.store,
    required this.asking,
    required this.detailed,
    required this.onDetailed,
    required this.onAsk,
    required this.onExpand,
    required this.isSide,
  });

  final FamilyStore store;
  final bool asking;

  /// A line for each person instead of only the faces.
  final bool detailed;
  final ValueChanged<bool> onDetailed;
  final VoidCallback onAsk;
  final VoidCallback onExpand;

  /// Next to the map instead of over its bottom.
  final bool isSide;

  @override
  State<_FamilySheet> createState() => _FamilySheetState();
}

class _FamilySheetState extends State<_FamilySheet>
    with TickerProviderStateMixin {
  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 380,
    ratio: 0.92,
  );

  final _facesKey = GlobalKey();
  final _listKey = GlobalKey();

  /// From the faces at 0 to a line for each person at 1. It follows the
  /// finger, and comes to rest at either end.
  late final _open = AnimationController(
    vsync: this,
    value: widget.detailed ? 1 : 0,
  );

  /// How far it is pushed down, in pixels, on the way to only the map. Below
  /// zero it is pulled further up than there is to show, and gives a little.
  late final _down = AnimationController.unbounded(vsync: this);
  bool _isHeld = false;

  /// Pulled from the lines. A short pull then ends at the faces, and only a
  /// long one goes on to the map.
  bool _wasOpen = false;

  @override
  void initState() {
    super.initState();
    // Coming back from only the map.
    _down.value = 120;
    _rest(_down, 0, 0);
  }

  @override
  void didUpdateWidget(_FamilySheet old) {
    super.didUpdateWidget(old);
    if (old.detailed != widget.detailed && !_isHeld) {
      _rest(_open, widget.detailed ? 1 : 0, 0);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    _down.dispose();
    super.dispose();
  }

  void _rest(AnimationController what, double to, double speed) {
    if (what.value == to) return;
    unawaited(
      what
          .animateWith(SpringSimulation(_spring, what.value, to, speed))
          .then((_) {
        if (mounted) what.value = to;
      }),
    );
  }

  /// How much taller the lines are than the faces.
  double get _taller {
    final list = _listKey.currentContext?.size?.height ??
        widget.store.members.length * 64.0;
    final faces = _facesKey.currentContext?.size?.height ?? 108;
    return math.max(12, list - faces);
  }

  void _pull(DragUpdateDetails drag) {
    final by = drag.primaryDelta ?? 0;
    if (_down.value < 0) {
      _down.value = math.min(0, _down.value + by * 0.35);
    } else if (_down.value > 0 || by > 0 && _open.value == 0) {
      _down.value = math.max(0, _down.value + by);
    } else if (by < 0 && _open.value == 1) {
      _down.value = by * 0.35;
    } else if (widget.store.members.length > 1) {
      _open.value -= by / _taller;
    }
  }

  void _letGo(DragEndDetails drag) {
    final speed = drag.primaryVelocity ?? 0;
    if (_down.value > 0) {
      _isHeld = false;
      if (speed > 300 && !_wasOpen || _down.value > 90 && speed > -300) {
        widget.onExpand();
      } else {
        _rest(_down, 0, speed.clamp(-800, 800));
        if (_wasOpen) widget.onDetailed(false);
      }
      return;
    }
    if (_down.value < 0) _rest(_down, 0, 0);
    final up = speed.abs() > 250 ? speed < 0 : _open.value > 0.5;
    final on = up && widget.store.members.length > 1;
    _rest(_open, on ? 1 : 0, (-speed / _taller).clamp(-8, 8));
    widget.onDetailed(on);
    _isHeld = false;
  }

  @override
  Widget build(BuildContext context) {
    final _FamilySheet(
      :store,
      :asking,
      :detailed,
      :onDetailed,
      :onAsk,
      :onExpand,
      :isSide,
    ) = widget;
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final members = store.members;
    final alone = members.length == 1;
    final together = isShort(context) ? null : store.togetherAt;
    final list = ListView(
      shrinkWrap: !isSide,
      padding: EdgeInsets.zero,
      children: [
        for (final (i, m) in members.indexed)
          _MemberRow(
            store: store,
            member: m,
            color: lookColor(m.color, i),
          ),
      ],
    );
    final people = isSide
        ? Expanded(child: list)
        : AnimatedBuilder(
            animation: _open,
            builder: (context, _) {
              final t = _open.value;
              return Column(
                children: [
                  if (t < 1)
                    _Part(
                      shown: 1 - t,
                      opacity: 1 - t * 2,
                      child: KeyedSubtree(
                        key: _facesKey,
                        child: _Faces(store: store),
                      ),
                    ),
                  if (t > 0)
                    _Part(
                      shown: t,
                      opacity: t * 2 - 1,
                      child: ConstrainedBox(
                        key: _listKey,
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height *
                              (_isTight(context) ? 0.3 : 0.42),
                        ),
                        child: list,
                      ),
                    ),
                ],
              );
            },
          );
    final panel = MapPanel(
      isSide: isSide,
      hasHandle: true,
      child: Column(
        mainAxisSize: isSide ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!isSide)
            Center(
              child: Tooltip(
                message: s.expandMap,
                child: Semantics(
                  button: true,
                  label: s.expandMap,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onExpand,
                    child: SizedBox(
                      width: 88,
                      height: 26,
                      child: Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: palette.muted.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Semantics(
            button: !isSide && !alone,
            hint: isSide || alone
                ? null
                : detailed
                    ? s.hideDetails
                    : s.showDetails,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: isSide || alone ? null : () => onDetailed(!detailed),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        store.family?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge?.copyWith(fontSize: 20),
                      ),
                    ),
                    if (!isSide && !alone)
                      RotationTransition(
                        turns: _open.drive(Tween(begin: 0, end: 0.5)),
                        child: Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: palette.muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: isShort(context) ? 6 : 12),
          if (together != null) _Together(place: together),
          people,
          SizedBox(height: isShort(context) ? 8 : 16),
          if (alone) ...[
            FilledButton.icon(
              onPressed: () => openInvite(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(s.inviteFamily),
            ),
            if (!_isTight(context)) ...[
              const SizedBox(height: 8),
              Text(
                s.aloneNote,
                textAlign: TextAlign.center,
                style: text.bodySmall,
              ),
            ],
          ] else
            Row(
              children: [
                Expanded(
                  child: Pressable(
                    child: FilledButton(
                      onPressed: asking ? null : onAsk,
                      child: Text(asking ? s.asking : s.whereAreYou),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Pressable(
                  child: IconButton(
                    tooltip: s.more,
                    color: palette.ink,
                    style: IconButton.styleFrom(
                      backgroundColor: palette.soft,
                      fixedSize: const Size.square(54),
                    ),
                    onPressed: () => showMoreSheet(context),
                    icon: const Icon(Icons.add_rounded, size: 28),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
    if (isSide) return panel;
    return GestureDetector(
      onVerticalDragStart: (_) {
        _isHeld = true;
        _wasOpen = _open.value > 0.5;
        _open.stop();
        _down.stop();
      },
      onVerticalDragUpdate: _pull,
      onVerticalDragEnd: _letGo,
      onVerticalDragCancel: () => _isHeld = false,
      child: AnimatedBuilder(
        animation: _down,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, math.max(0, _down.value)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _down.value < 0 ? palette.surface : Colors.transparent,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Padding(
              padding: EdgeInsets.only(bottom: math.max(0, -_down.value)),
              child: child,
            ),
          ),
        ),
        child: panel,
      ),
    );
  }
}

/// A part of its child, from the top, while it gives way to another.
class _Part extends StatelessWidget {
  const _Part({
    required this.shown,
    required this.opacity,
    required this.child,
  });

  final double shown;
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
        clipper: shown == 1 ? const _NoClip() : null,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          heightFactor: shown,
          child: Opacity(opacity: opacity.clamp(0, 1), child: child),
        ),
      );
}

/// At rest the faces may run on to the edge of the phone.
class _NoClip extends CustomClipper<Rect> {
  const _NoClip();

  @override
  Rect getClip(Size size) => (Offset.zero & size).inflate(40);

  @override
  bool shouldReclip(_NoClip old) => false;
}

/// Everyone in one row: the face, the name and where they are.
class _Faces extends StatelessWidget {
  const _Faces({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          for (final (i, member) in store.members.indexed)
            SizedBox(
              width: 84 * scale.clamp(1, 1.4),
              child: _face(context, member, lookColor(member.color, i)),
            ),
        ],
      ),
    );
  }

  Widget _face(BuildContext context, Member member, Color color) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final paused = member.isPausedAt(store.now);
    final reply = store.recentReplyOf(member);
    final battery = member.battery;
    final low = battery != null && battery <= 20 && !paused;
    return Semantics(
      button: true,
      child: Pressable(
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => context
              .findAncestorStateOfType<MapScreenState>()
              ?.meet(member.id),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  MemberAvatar(
                    member: member,
                    color: paused ? SirbnaColors.slate : color,
                    radius: 27,
                  ),
                  // Only when it is worth knowing.
                  if (low)
                    PositionedDirectional(
                      end: -4,
                      bottom: -2,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: palette.surface,
                        child: Icon(
                          Icons.battery_alert_rounded,
                          size: 17,
                          color: palette.danger,
                          semanticLabel: s.battery(battery),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                member.isMe ? s.me : member.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontSize: 14, height: 1.3),
              ),
              Text(
                reply != null ? s.quick(reply) : whereShort(s, store, member),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(
                  color: reply != null ? palette.accent : palette.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The moment the name is about: the whole flock is in one place.
class _Together extends StatelessWidget {
  const _Together({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: SirbnaColors.gold,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 40,
              height: 24,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 8,
                    child: Bird(width: 20, color: SirbnaColors.navy),
                  ),
                  Positioned(
                    left: 17,
                    top: 0,
                    child: Bird(width: 23, color: SirbnaColors.navy),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                S.of(context).together(place.name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: SirbnaColors.navy,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.store,
    required this.member,
    required this.color,
  });

  final FamilyStore store;
  final Member member;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final paused = member.isPausedAt(store.now);
    final battery = member.battery;
    final low = battery != null && battery <= 20;
    final reply = store.recentReplyOf(member);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context
              .findAncestorStateOfType<MapScreenState>()
              ?.meet(member.id),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: isShort(context) ? 6 : 12),
        child: Row(
          children: [
            MemberAvatar(
              member: member,
              color: paused ? SirbnaColors.slate : color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.isMe ? s.mine(member.name) : member.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
                  Text(
                    whereabouts(s, store, member),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            if (reply != null)
              Container(
                constraints: const BoxConstraints(maxWidth: 130),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  s.quick(reply),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: palette.ink),
                ),
              )
            else if (battery != null && !paused) ...[
              Text(
                '$battery%',
                textDirection: TextDirection.ltr,
                style: text.bodySmall?.copyWith(
                  color: low ? palette.danger : palette.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                low ? Icons.battery_alert_rounded : Icons.battery_full_rounded,
                size: 18,
                color: low ? palette.danger : palette.muted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _placeColor(Place place) => lookColor(place.color, 0);

/// A small icon in the middle of each saved place.
class _PlaceLayer extends StatelessWidget {
  const _PlaceLayer({required this.places});

  final List<Place> places;

  @override
  Widget build(BuildContext context) {
    // From far away they would only be in the way.
    if (MapCamera.of(context).zoom < 13) return const SizedBox.shrink();
    return MarkerLayer(
      markers: [
        for (final place in places)
          Marker(
            point: place.center,
            width: 30,
            height: 30,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _placeColor(place),
                shape: BoxShape.circle,
                border: Border.all(color: context.palette.surface, width: 2),
              ),
              child: Icon(placeIcon(place), size: 16, color: Colors.white),
            ),
          ),
      ],
    );
  }
}

/// Where the family is meeting, and where people are on their way to.
class _PlanLayer extends StatelessWidget {
  const _PlanLayer({required this.plans});

  final Plans plans;

  @override
  Widget build(BuildContext context) {
    final meetup = plans.meetup;
    Marker flag(LatLng at, IconData icon, Color color, Color ink) => Marker(
          point: at,
          width: 36,
          height: 36,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: const [
                  BoxShadow(color: Color(0x4012304A), blurRadius: 6),
                ],
              ),
              child: Icon(icon, size: 19, color: ink),
            ),
          ),
        );
    return MarkerLayer(
      markers: [
        for (final trip in plans.trips)
          if (trip.to != meetup?.position)
            flag(
              trip.to,
              Icons.sports_score_rounded,
              SirbnaColors.navy,
              Colors.white,
            ),
        if (meetup != null)
          flag(
            meetup.position,
            Icons.flag_rounded,
            SirbnaColors.gold,
            SirbnaColors.navy,
          ),
      ],
    );
  }
}
