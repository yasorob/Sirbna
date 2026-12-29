import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/run_or_explain.dart';

/// The map moves under a fixed pin. The pin's tip marks the new place.
class AddPlaceScreen extends StatefulWidget {
  const AddPlaceScreen({super.key});

  @override
  State<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<AddPlaceScreen> {
  final _name = TextEditingController();
  final _map = MapController();
  late LatLng _center = StoreScope.read(context).myPosition ??
      StoreScope.read(context).me?.position ??
      defaultCenter;
  bool _saving = false;
  double _radius = 150;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسم المكان');
      return;
    }
    final navigator = Navigator.of(context);
    final repository = StoreScope.read(context).repository;
    setState(() => _saving = true);
    final saved = await runOrExplain(
      context,
      () => repository.addPlace(name, _center, _radius),
    );
    if (saved) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مكان جديد')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    maxZoom: maxMapZoom,
                    backgroundColor: mapBackground,
                    initialCenter: _center,
                    initialZoom: 17,
                    onPositionChanged: (camera, _) =>
                        setState(() => _center = camera.center),
                  ),
                  children: [
                    const BrandTiles(),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: _center,
                          radius: _radius,
                          useRadiusInMeter: true,
                          color: SirbnaColors.teal.withValues(alpha: 0.18),
                          borderColor: SirbnaColors.teal,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  ],
                ),
                const IgnorePointer(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 72),
                    child: SirbnaPin(
                      height: 72,
                      color: SirbnaColors.teal,
                      raised: true,
                    ),
                  ),
                ),
                const Positioned(bottom: 0, left: 0, child: MapCredit()),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('حرّك الخريطة لين يصير الدبوس على المكان بالضبط.'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final name in const ['البيت', 'المدرسة', 'الدوام'])
                        ActionChip(
                          label: Text(name),
                          backgroundColor: SirbnaColors.breeze,
                          side: BorderSide.none,
                          onPressed: () => setState(() {
                            _name.text = name;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    decoration: InputDecoration(
                      labelText: 'اسم المكان',
                      errorText: _error,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('المسافة حول المكان: ${_radius.round()} متر'),
                  Slider(
                    value: _radius,
                    min: 100,
                    max: 500,
                    divisions: 8,
                    label: '${_radius.round()}',
                    onChanged: (v) => setState(() => _radius = v),
                  ),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('حفظ المكان'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
