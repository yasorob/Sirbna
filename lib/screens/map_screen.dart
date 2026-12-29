import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/location_service.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/time_label.dart';
import 'invite_screen.dart';
import 'sos_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  bool _asked = false;
  bool _centered = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  Future<void> _ask(FamilyStore store) async {
    setState(() => _asked = true);
    final sent = await runOrExplain(
      context,
      store.repository.askWhereEveryoneIs,
    );
    if (!sent) {
      if (mounted) setState(() => _asked = false);
      return;
    }
    // A short wait between questions keeps the button from being spammed.
    await Future<void>.delayed(const Duration(seconds: 20));
    if (mounted) setState(() => _asked = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final members = store.members;
    if (members.isEmpty) {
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
    final mine = store.myPosition ?? store.me?.position;
    if (!_centered && mine != null) {
      _centered = true;
      // The map can only be moved once it is on the screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _map.move(mine, 15);
      });
    }
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: mine ?? defaultCenter,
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
                  _MemberLayer(store: store),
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
                        onTap: switch (m.position) {
                          final position? => () => _map.move(position, 16),
                          null => null,
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (members.length == 1)
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const InviteScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('ادعُ العيلة'),
                )
              else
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
}

/// The pins. People close together on the screen are spread out sideways, at
/// any zoom, so no one is hidden.
class _MemberLayer extends StatelessWidget {
  const _MemberLayer({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final placed = <Offset>[];
    final markers = <Marker>[];
    for (final (i, m) in store.members.indexed) {
      final position = m.position;
      if (position == null) continue;
      final spot = camera.latLngToScreenOffset(position);
      final near = placed
          .where(
            (p) =>
                (p.dx - spot.dx).abs() < 48 && (p.dy - spot.dy).abs() < 60,
          )
          .length;
      placed.add(spot);
      final side = near.isOdd ? 1 : -1;
      markers.add(
        Marker(
          point: position,
          width: MemberPin.width,
          height: MemberPin.height,
          alignment: Alignment.topCenter,
          child: Transform.translate(
            offset: Offset(((near + 1) ~/ 2) * side * 52, 0),
            child: MemberPin(
              member: m,
              color: memberColor(i),
              paused: m.isPausedAt(store.now),
            ),
          ),
        ),
      );
    }
    return MarkerLayer(markers: markers);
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
    final status = !store.connected
        ? 'ما في اتصال. الأماكن ممكن تكون قديمة.'
        : (store.me?.isPausedAt(store.now) ?? false)
            ? 'مشاركتك متوقفة'
            : store.myPosition == null
                ? 'ندوّر على مكانك...'
                : 'مكانك ظاهر للعيلة';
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
                store.family?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                problem ?? status,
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final paused = member.isPausedAt(store.now);
    final battery = member.battery;
    final low = battery != null && battery <= 20;
    final place = store.placeOf(member)?.name;
    final updatedAt = member.updatedAt;
    final ago = updatedAt == null ? null : agoLabel(updatedAt, store.now);
    final where = paused
        ? 'المشاركة متوقفة'
        : ago == null
            ? 'المكان لسا ما وصل'
            : place == null
                ? 'آخر تحديث: $ago'
                : '$place، $ago';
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
        member.label,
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
