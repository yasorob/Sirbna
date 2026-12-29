import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/location_service.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/member_pin.dart';
import '../widgets/time_label.dart';
import 'sos_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  bool _asked = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _ask(FamilyStore store) async {
    setState(() => _asked = true);
    await store.repository.askWhereEveryoneIs();
    // A short wait between questions keeps the button from being spammed.
    await Future<void>.delayed(const Duration(seconds: 20));
    if (mounted) setState(() => _asked = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final members = store.members;
    if (members.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: (store.me ?? members.first).position,
                  initialZoom: 14,
                ),
                children: [
                  buildTiles(),
                  CircleLayer(
                    circles: [
                      for (final p in store.places)
                        CircleMarker(
                          point: p.center,
                          radius: p.radius,
                          useRadiusInMeter: true,
                          color: SirbnaColors.teal.withValues(alpha: 0.18),
                          borderColor: SirbnaColors.teal,
                          borderStrokeWidth: 2,
                        ),
                    ],
                  ),
                  MarkerLayer(markers: _markers(store)),
                ],
              ),
              const Positioned(
                bottom: 0,
                left: 0,
                child: MapCredit(),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _Header(store: store)),
                      const SizedBox(width: 10),
                      SizedBox.square(
                        dimension: 58,
                        child: FloatingActionButton(
                          heroTag: 'sos',
                          tooltip: 'زر النجدة',
                          backgroundColor: SirbnaColors.danger,
                          foregroundColor: Colors.white,
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SosScreen(),
                            ),
                          ),
                          child: const Icon(Icons.sos, size: 30),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.31,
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
                        onTap: () => _map.move(m.position, 16),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _asked ? null : () => _ask(store),
                child: Text(_asked ? 'سألناهم' : 'وينكم؟'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// People at the same spot are spread out sideways so no one is hidden.
  List<Marker> _markers(FamilyStore store) {
    const distance = Distance();
    final placed = <LatLng>[];
    final markers = <Marker>[];
    for (final (i, m) in store.members.indexed) {
      final near = placed
          .where((p) => distance.as(LengthUnit.Meter, p, m.position) < 40)
          .length;
      placed.add(m.position);
      final side = near.isOdd ? 1 : -1;
      markers.add(
        Marker(
          point: m.position,
          width: MemberPin.width,
          height: MemberPin.height,
          alignment: Alignment.topCenter,
          child: Transform.translate(
            offset: Offset(((near + 1) ~/ 2) * side * 48, 0),
            child: MemberPin(
              member: m,
              color: memberColor(i),
              paused: m.isPausedAt(store.now),
            ),
          ),
        ),
      );
    }
    return markers;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final problem = switch (store.locationAccess) {
      LocationAccess.denied => 'مكانك ما ينشاف. اضغط للسماح بالموقع.',
      LocationAccess.blocked => 'اسمح بالموقع من إعدادات الجوال.',
      LocationAccess.serviceOff => 'شغّل خدمة الموقع في الجوال.',
      _ => null,
    };
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: problem == null ? null : store.shareMyLocation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                store.familyName ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                problem ??
                    (store.repository.isDemo
                        ? 'نسخة تجريبية، عيلة خيالية'
                        : 'المشاركة شغّالة'),
                style: const TextStyle(
                  fontSize: 13,
                  color: SirbnaColors.slate,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.store,
    required this.member,
    required this.color,
    required this.onTap,
  });

  final FamilyStore store;
  final Member member;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final paused = member.isPausedAt(store.now);
    final battery = member.battery;
    final low = battery != null && battery <= 20;
    final where = paused
        ? 'المشاركة متوقفة'
        : '${store.placeOf(member)?.name ?? 'بالطريق'}، '
            '${agoLabel(member.updatedAt, store.now)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: paused ? SirbnaColors.slate : color,
        foregroundColor: Colors.white,
        child: Text(
          member.initials,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      title: Text(
        member.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(where),
      trailing: battery == null || paused
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  low ? Icons.battery_alert : Icons.battery_std,
                  size: 20,
                  color: low ? SirbnaColors.danger : SirbnaColors.slate,
                ),
                const SizedBox(width: 4),
                Text(
                  '$battery%',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: low ? SirbnaColors.danger : SirbnaColors.slate,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
    );
  }
}
