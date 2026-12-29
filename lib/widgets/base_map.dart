import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:latlong2/latlong.dart';

import '../theme.dart';

/// Riyadh, until the phone knows where it is.
const defaultCenter = LatLng(24.7136, 46.6753);

/// Behind the map while it loads. The same color as the map's land.
const mapBackground = Color(0xFFEDF5F4);

const maxMapZoom = 19.0;

/// The streets, in the brand's colors.
///
/// The map data comes from OpenFreeMap: free, without a key or a limit. It is
/// drawn on the phone from assets/map_style.json, so it stays sharp on every
/// screen and at every zoom. If it can't be loaded, OpenStreetMap's pictures
/// take its place.
class BrandTiles extends StatefulWidget {
  const BrandTiles({super.key});

  /// Tests have no network.
  @visibleForTesting
  static bool hidden = false;

  static Future<vt.Style>? _style;

  /// One style for all maps, kept until the app closes.
  static Future<vt.Style> _load() => _style ??= const vt.StyleReader(
        uri: 'asset://assets/map_style.json',
      ).read();

  @override
  State<BrandTiles> createState() => _BrandTilesState();
}

class _BrandTilesState extends State<BrandTiles> {
  vt.Style? _style;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (!BrandTiles.hidden) _read();
  }

  Future<void> _read() async {
    try {
      final style = await BrandTiles._load();
      if (mounted) setState(() => _style = style);
    } on Object {
      BrandTiles._style = null; // The next map tries again.
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    if (style != null) {
      return vt.VectorTileLayer(
        theme: style.theme,
        tileProviders: style.providers,
      );
    }
    if (_failed) {
      return TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'com.sirbna.sirbna',
      );
    }
    return const SizedBox.shrink();
  }
}

/// The credit that the map data's licenses require on every map.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Text(
            'OpenFreeMap © OpenMapTiles © OpenStreetMap',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 9.5, color: SirbnaColors.slate),
          ),
        ),
      ),
    );
  }
}
