import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../data/demo_family_repository.dart';
import '../theme.dart';
import '../widgets/base_map.dart';

/// The map moves under a fixed pin. The pin's tip marks the new place.
class AddPlaceScreen extends StatefulWidget {
  const AddPlaceScreen({super.key});

  @override
  State<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<AddPlaceScreen> {
  final _name = TextEditingController();
  late LatLng _center =
      StoreScope.read(context).me?.position ?? DemoFamilyRepository.home;
  double _radius = 150;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسم المكان');
      return;
    }
    final navigator = Navigator.of(context);
    await StoreScope.read(context).addPlace(name, _center, _radius);
    navigator.pop();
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
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 16,
                    onPositionChanged: (camera, _) =>
                        setState(() => _center = camera.center),
                  ),
                  children: [
                    buildTiles(),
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
                    child: SirbnaPin(height: 72, color: SirbnaColors.teal),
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
                  TextField(
                    controller: _name,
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
                    onPressed: _save,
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
