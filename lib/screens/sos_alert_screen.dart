import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/time_label.dart';

/// Someone in the family pressed the emergency button. Turns calm by itself
/// when they cancel it.
class SosAlertScreen extends StatelessWidget {
  const SosAlertScreen({super.key, required this.message});

  final FamilyMessage message;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cancelled = !store.activeSos.any((m) => m.id == message.id);
    final position = message.position;
    final ago = agoLabel(message.at, store.now);
    final text = Theme.of(context).textTheme;
    final color = cancelled ? SirbnaColors.teal : SirbnaColors.danger;
    return Scaffold(
      backgroundColor: color,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                cancelled ? Icons.check_circle_rounded : Icons.sos,
                size: 64,
                color: Colors.white,
              ),
              Text(
                cancelled
                    ? 'انتهى نداء ${message.memberName}'
                    : 'نداء نجدة من ${message.memberName}',
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(color: Colors.white),
              ),
              Text(
                cancelled
                    ? 'النداء ما عاد شغّال. تطمّن عليهم باتصال.'
                    : position == null
                        ? '$ago. المكان مو معروف.'
                        : ago,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: position == null
                    ? const SizedBox()
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Stack(
                          children: [
                            FlutterMap(
                              options: MapOptions(
                                initialCenter: position,
                                initialZoom: 17,
                                maxZoom: maxMapZoom,
                                backgroundColor: mapBackground,
                              ),
                              children: [
                                const BrandTiles(),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: position,
                                      width: 60,
                                      height: 80,
                                      alignment: Alignment.topCenter,
                                      child: SirbnaPin(
                                        height: 80,
                                        color: color,
                                        raised: true,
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
              if (!cancelled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'اتصلوا الحين. لو في خطر، اتصلوا بالطوارئ.',
                    textAlign: TextAlign.center,
                    style: text.titleMedium?.copyWith(color: Colors.white),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: color,
                ),
                onPressed: () => Navigator.pop(context),
                child: Text(cancelled ? 'الحمد لله' : 'شفته، سكّر التنبيه'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
