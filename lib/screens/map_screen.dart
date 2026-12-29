import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/location_service.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/member_layer.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/time_label.dart';
import 'ask_sheet.dart';
import 'invite_screen.dart';
import 'sos_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _bottom = GlobalKey();
  bool _asking = false;
  bool _centered = false;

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

  void _showEveryone(FamilyStore store) {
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
            options: const MapOptions(
              initialCenter: defaultCenter,
              initialZoom: 12,
              maxZoom: maxMapZoom,
              backgroundColor: mapBackground,
              interactionOptions: InteractionOptions(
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
                      color: SirbnaColors.teal.withValues(alpha: 0.13),
                      borderColor: SirbnaColors.teal.withValues(alpha: 0.6),
                      borderStrokeWidth: 1.5,
                    ),
                ],
              ),
              MemberLayer(store: store),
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
                      tooltip: 'شوف الكل',
                      elevation: 2,
                      backgroundColor: Colors.white,
                      foregroundColor: SirbnaColors.tealDark,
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
                onShow: (position) => _moveTo(position, 17),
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
                child: const Text('ما في اتصال. جرّب مرة ثانية'),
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
        tooltip: 'زر النجدة',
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
    final problem = switch (store.locationAccess) {
      LocationAccess.denied => 'مكانك ما ينشاف. اضغط للسماح بالموقع',
      LocationAccess.blocked => 'اسمح بالموقع من إعدادات الجوال',
      LocationAccess.serviceOff => 'شغّل خدمة الموقع في الجوال',
      _ => null,
    };
    final paused = store.me?.isPausedAt(store.now) ?? false;
    final (text, color, icon, onTap) = store.mySos != null
        ? (
            'نداؤك شغّال. اضغط لإلغائه',
            SirbnaColors.danger,
            Icons.sos,
            () => openSos(context),
          )
        : problem != null
            ? (
                problem,
                SirbnaColors.navy,
                Icons.location_off_rounded,
                () {
                  store.shareMyLocation();
                },
              )
            : !store.connected
                ? (
                    'ما في اتصال. الأماكن ممكن تكون قديمة',
                    SirbnaColors.navy,
                    Icons.cloud_off_rounded,
                    () {
                      store.refresh();
                    },
                  )
                : paused
                    ? (
                        'مشاركتك متوقفة',
                        SirbnaColors.slate,
                        Icons.pause_rounded,
                        null,
                      )
                    : store.myPosition == null
                        ? (
                            'ندوّر على مكانك...',
                            SirbnaColors.slate,
                            Icons.my_location_rounded,
                            null,
                          )
                        : (
                            'مكانك ظاهر للعيلة',
                            SirbnaColors.tealDark,
                            Icons.check_circle_rounded,
                            null,
                          );
    return Material(
      color: store.mySos != null ? SirbnaColors.danger : Colors.white,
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
    required this.onShow,
  });

  final FamilyStore store;
  final bool asking;
  final VoidCallback onAsk;
  final ValueChanged<LatLng> onShow;

  void _invite(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const InviteScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final members = store.members;
    final alone = members.length == 1;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Color(0x2612304A), blurRadius: 18)],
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
                  tooltip: 'ادعُ أحد للعيلة',
                  color: SirbnaColors.tealDark,
                  style: IconButton.styleFrom(
                    backgroundColor: SirbnaColors.breeze,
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
                    color: memberColor(i),
                    onShow: onShow,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (alone)
            FilledButton.icon(
              onPressed: () => _invite(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('ادعُ العيلة'),
            )
          else
            FilledButton(
              onPressed: asking ? null : onAsk,
              child: Text(asking ? 'نسألهم...' : 'وينكم؟'),
            ),
          const SizedBox(height: 6),
          Text(
            alone
                ? 'أنت لحالك هنا. أرسل لهم الرمز ويطلعون على خريطتك.'
                : 'يسأل العيلة كلها، ويردّون عليك بضغطة وحدة.',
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
    required this.onShow,
  });

  final FamilyStore store;
  final Member member;
  final Color color;
  final ValueChanged<LatLng> onShow;

  String _where(bool paused) {
    if (paused) return 'المشاركة متوقفة';
    final updatedAt = member.updatedAt;
    if (updatedAt == null) return 'المكان لسا ما وصل';
    final distance = member.isMe ? null : store.distanceTo(member);
    final where = store.placeOf(member)?.name ??
        (distance == null ? null : distanceLabel(distance));
    final ago = agoLabel(updatedAt, store.now);
    return where == null ? ago : '$where · $ago';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final paused = member.isPausedAt(store.now);
    final battery = member.battery;
    final low = battery != null && battery <= 20;
    final position = member.position;
    final reply = store.recentReplyOf(member);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: position == null ? null : () => onShow(position),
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
                  Text(member.label, style: text.titleMedium),
                  Text(_where(paused), style: text.bodySmall),
                ],
              ),
            ),
            if (reply != null)
              Container(
                constraints: const BoxConstraints(maxWidth: 130),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: SirbnaColors.breeze,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  reply,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: SirbnaColors.navy),
                ),
              )
            else if (battery != null && !paused) ...[
              Text(
                '$battery%',
                textDirection: TextDirection.ltr,
                style: text.bodySmall?.copyWith(
                  color: low ? SirbnaColors.danger : SirbnaColors.slate,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Icon(
                low ? Icons.battery_alert_rounded : Icons.battery_full_rounded,
                size: 18,
                color: low ? SirbnaColors.danger : SirbnaColors.slate,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
