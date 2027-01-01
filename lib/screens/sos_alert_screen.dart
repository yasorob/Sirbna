import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';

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
    final photo = store.memberById(message.memberId)?.photo;
    final s = S.of(context);
    final ago = s.ago(message.at, store.now);
    final text = Theme.of(context).textTheme;
    final color = cancelled ? SirbnaColors.tealDark : SirbnaColors.fazaa;
    final words = [
              Icon(
                cancelled ? Icons.check_circle_rounded : Icons.campaign_rounded,
                size: 64,
                color: color,
              ),
              Text(
                cancelled
                    ? s.sosOver(message.memberName)
                    : s.sosFrom(message.memberName),
                textAlign: TextAlign.center,
                style: text.headlineSmall?.copyWith(color: SirbnaColors.navy),
              ),
              Text(
                cancelled
                    ? s.sosOverNote
                    : position == null
                        ? '$ago. ${s.placeUnknown}'
                        : ago,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: SirbnaColors.navy),
              ),
    ];
    final map = position == null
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
                                backgroundColor: context.palette.map,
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
                                      child: Stack(
                                        alignment: Alignment.topCenter,
                                        children: [
                                          SirbnaPin(
                                            height: 80,
                                            color: color,
                                            raised: true,
                                            solid: photo != null,
                                          ),
                                          if (photo != null)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 5),
                                              child: PersonPhoto(
                                                photo: photo,
                                                size: 47,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: MapCredit(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
    final actions = [
              if (store.memberById(message.memberId)?.phone
                  case final phone? when !cancelled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: SirbnaColors.navy,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => openLink(context, phoneLink(phone)),
                    icon: const Icon(Icons.call_rounded),
                    label: Text(s.phoneCall),
                  ),
                ),
              if (!cancelled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    s.sosCallNow,
                    textAlign: TextAlign.center,
                    style: text.titleMedium?.copyWith(color: SirbnaColors.navy),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(context),
                child: Text(cancelled ? s.thankGod : s.sosSeen),
              ),
    ];
    return Scaffold(
      backgroundColor:
          cancelled ? SirbnaColors.breeze : SirbnaColors.fazaaSoft,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: isWide(context)
              ? Row(
                  children: [
                    if (position != null) ...[
                      Expanded(child: map),
                      const SizedBox(width: 24),
                    ],
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Narrow(
                            width: 460,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...words,
                                const SizedBox(height: 16),
                                ...actions,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...words,
                    const SizedBox(height: 16),
                    Expanded(child: map),
                    const SizedBox(height: 16),
                    ...actions,
                  ],
                ),
        ),
      ),
    );
  }
}
