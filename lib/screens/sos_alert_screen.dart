import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/time_label.dart';

/// Someone in the family pressed the emergency button.
class SosAlertScreen extends StatelessWidget {
  const SosAlertScreen({super.key, required this.message});

  final FamilyMessage message;

  @override
  Widget build(BuildContext context) {
    final position = message.position;
    final ago = agoLabel(message.at, StoreScope.of(context).now);
    return Scaffold(
      backgroundColor: SirbnaColors.danger,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.sos, size: 64, color: Colors.white),
              Text(
                'نداء نجدة من ${message.memberName}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                position == null ? '$ago. المكان مو معروف.' : ago,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 17),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: position == null
                    ? const SizedBox()
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Stack(
                          children: [
                            FlutterMap(
                              options: MapOptions(
                                initialCenter: position,
                                initialZoom: 16,
                              ),
                              children: [
                                buildTiles(),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: position,
                                      width: 60,
                                      height: 72,
                                      alignment: Alignment.topCenter,
                                      child: const SirbnaPin(
                                        height: 72,
                                        color: SirbnaColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Positioned(
                              bottom: 0,
                              left: 0,
                              child: MapCredit(),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              const Text(
                'اتصلوا الحين. لو في خطر، اتصلوا بالطوارئ.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 17),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: SirbnaColors.danger,
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('شفته'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
