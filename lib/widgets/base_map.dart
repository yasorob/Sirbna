import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:latlong2/latlong.dart';

import '../theme.dart';

/// Riyadh, until the phone knows where it is.
const defaultCenter = LatLng(24.7136, 46.6753);

const maxMapZoom = 19.0;

/// The streets, in the brand's colors.
///
/// The map data comes from OpenFreeMap: free, without a key or a limit. It is
/// drawn on the phone from assets/map_style.json (or its night version), so it
/// stays sharp on every screen and at every zoom. If it can't be loaded, OpenStreetMap's pictures
/// take its place.
class BrandTiles extends StatefulWidget {
  const BrandTiles({super.key});

  /// Tests have no network.
  @visibleForTesting
  static bool hidden = false;

  /// One day and one night style for all maps, kept until the app closes.
  static final _styles = <Brightness, Future<vt.Style>>{};

  static Future<vt.Style> _load(Brightness time) =>
      _styles[time] ??= vt.StyleReader(
        uri: time == Brightness.dark
            ? 'asset://assets/map_style_dark.json'
            : 'asset://assets/map_style.json',
      ).read();

  @override
  State<BrandTiles> createState() => _BrandTilesState();
}

class _BrandTilesState extends State<BrandTiles> {
  vt.Style? _style;
  Brightness? _time;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final time = Theme.of(context).brightness;
    if (BrandTiles.hidden || time == _time) return;
    _time = time;
    _read(time);
  }

  Future<void> _read(Brightness time) async {
    try {
      final style = await BrandTiles._load(time);
      if (mounted && time == _time) setState(() => _style = style);
    } on Object {
      BrandTiles._styles.remove(time)?.ignore(); // The next map tries again.
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    if (style != null) {
      return vt.VectorTileLayer(
        key: ValueKey(style),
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
          color: context.palette.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          child: Text(
            'OpenFreeMap © OpenMapTiles © OpenStreetMap',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 9.5, color: context.palette.muted),
          ),
        ),
      ),
    );
  }
}
