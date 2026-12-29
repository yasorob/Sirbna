import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme.dart';

/// Riyadh, until the phone knows where it is.
const defaultCenter = LatLng(24.7136, 46.6753);

/// Free OpenStreetMap tiles.
///
/// Their public server is fine for trying the app with a few families. Before
/// a wide launch, change [urlTemplate] to another tile provider, because the
/// server's rules don't allow heavy use.
TileLayer buildTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.sirbna.sirbna',
    );

/// The credit that OpenStreetMap requires on every map.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white.withValues(alpha: 0.85),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: const Text(
        '© OpenStreetMap contributors',
        textDirection: TextDirection.ltr,
        style: TextStyle(fontSize: 11, color: SirbnaColors.navy),
      ),
    );
  }
}
