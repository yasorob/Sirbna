import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/location_service.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/member_layer.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import 'ask_sheet.dart';
import 'invite_screen.dart';
import 'member_sheet.dart';
import 'sos_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => MapScreenState();
}

/// Public so that the chat can show a sent location here.
class MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _bottom = GlobalKey();
  bool _asking = false;
  bool _centered = false;

  /// A location someone sent in the chat.
  (LatLng, String)? _spot;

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

  /// How much of the map lies under the family's sheet and the buttons on it.
  double get _covered => _bottom.currentContext?.size?.height ?? 0;

  void _moveTo(LatLng position, double zoom) =>
      _map.move(position, zoom, offset: Offset(0, -_covered / 2 + 40));

  void showSpot(LatLng position, String label) {
    setState(() => _spot = (position, label));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moveTo(position, 17);
    });
  }

  void _showEveryone(FamilyStore store) {
    if (_spot != null) setState(() => _spot = null);
    final spots = _spots(store);
    if (spots.isEmpty) return;
    const distance = Distance();
    final together = spots.every(
      (p) => distance.as(LengthUnit.Meter, spots.first, p) < 60,
    );
    if (together) {
      _moveTo(spots.first, 17);
      return;
    }
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: spots,
        padding: EdgeInsets.fromLTRB(75, 170, 75, _covered + 30),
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
    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: defaultCenter,
              initialZoom: 12,
              maxZoom: maxMapZoom,
              backgroundColor: context.palette.map,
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
              if (_spot case (final position, final label)?)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: position,
                      width: MemberPin.width,
                      height: MemberPin.height,
                      child: MemberPin(
                        mark: const Icon(
                          Icons.place_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                        label: label,
                        color: SirbnaColors.slate,
                      ),
                    ),
                  ],
                ),
              MemberLayer(
                store: store,
                onTap: (members) {
                  if (members.length == 1) {
                    showMemberSheet(context, members.single.id);
                  }
                },
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: _Status(store: store),
                  ),
                ),
                const SizedBox(width: 10),
                const _SosButton(),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Column(
            key: _bottom,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: FloatingActionButton.small(
                      heroTag: 'everyone',
                      tooltip: S.of(context).showEveryone,
                      elevation: 2,
                      backgroundColor: context.palette.surface,
                      foregroundColor: context.palette.accent,
                      onPressed: () => _showEveryone(store),
                      child: const Icon(Icons.zoom_out_map_rounded),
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
              _FamilySheet(
                store: store,
                asking: _asking,
                onAsk: () => _ask(store),
              ),
            ],
          ),
        ),
      ],
    );
  }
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
        backgroundColor: SirbnaColors.danger,
        foregroundColor: Colors.white,
        onPressed: () => openSos(context),
        child: const Icon(Icons.sos, size: 30),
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
            SirbnaColors.danger,
            Icons.sos,
            () => openSos(context),
          )
        : problem != null
            ? (
                problem,
                palette.ink,
                Icons.location_off_rounded,
                () {
                  store.shareMyLocation();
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
                        : (
                            s.visible,
                            palette.accent,
                            Icons.check_circle_rounded,
                            null,
                          );
    return Material(
      color: store.mySos != null ? SirbnaColors.danger : palette.surface,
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

class _FamilySheet extends StatelessWidget {
  const _FamilySheet({
    required this.store,
    required this.asking,
    required this.onAsk,
  });

  final FamilyStore store;
  final bool asking;
  final VoidCallback onAsk;

  void _invite(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const InviteScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final members = store.members;
    final alone = members.length == 1;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [BoxShadow(color: Color(0x2612304A), blurRadius: 18)],
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  store.family?.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge,
                ),
              ),
              if (!alone)
                IconButton(
                  tooltip: s.inviteSomeone,
                  color: palette.accent,
                  style: IconButton.styleFrom(
                    backgroundColor: palette.soft,
                  ),
                  onPressed: () => _invite(context),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.24,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                for (final (i, m) in members.indexed)
                  _MemberRow(
                    store: store,
                    member: m,
                    color: lookColor(m.color, i),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (alone)
            FilledButton.icon(
              onPressed: () => _invite(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(s.inviteFamily),
            )
          else
            FilledButton(
              onPressed: asking ? null : onAsk,
              child: Text(asking ? s.asking : s.whereAreYou),
            ),
          const SizedBox(height: 6),
          Text(
            alone ? s.aloneNote : s.askNote,
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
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
      onTap: () => showMemberSheet(context, member.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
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
