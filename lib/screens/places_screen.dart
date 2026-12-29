import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/place_icon.dart';
import '../widgets/run_or_explain.dart';
import 'add_place_screen.dart';

class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  Future<void> _confirmRemove(
    BuildContext context,
    FamilyStore store,
    Place place,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('تحذف «${place.name}»؟'),
        content: const Text('بتوقف تنبيهات الوصول والخروج لهالمكان.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (!(remove ?? false) || !context.mounted) return;
    await runOrExplain(
      context,
      () => store.repository.removePlace(place.id),
    );
  }

  String _whoIsThere(FamilyStore store, Place place) {
    final names = [
      for (final m in store.members)
        if (store.placeOf(m)?.id == place.id) m.name,
    ];
    if (names.isEmpty) {
      return place.alerts ? 'ما في أحد هنا الحين' : 'بدون تنبيه';
    }
    return 'هنا الحين: ${names.join('، ')}';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        const BrandHeader(
          title: 'الأماكن',
          subtitle: 'نبلّغكم لما أحد يوصل أو يطلع.',
        ),
        Expanded(
          child: store.places.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Text(
                      'ابدؤوا بالبيت: أول ما يوصله أحد، يوصلكم خبر.',
                      textAlign: TextAlign.center,
                      style: text.bodyLarge
                          ?.copyWith(color: SirbnaColors.slate),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                  children: [
                    for (final place in store.places)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: SirbnaColors.mist,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 23,
                              backgroundColor: SirbnaColors.breeze,
                              foregroundColor: SirbnaColors.tealDark,
                              child: Icon(placeIcon(place.name)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(place.name, style: text.titleMedium),
                                  Text(
                                    _whoIsThere(store, place),
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'حذف ${place.name}',
                              color: SirbnaColors.slate,
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () =>
                                  _confirmRemove(context, store, place),
                            ),
                            Semantics(
                              label: 'تنبيهات ${place.name}',
                              child: Switch(
                                value: place.alerts,
                                activeTrackColor: SirbnaColors.tealDark,
                                onChanged: (on) => runOrExplain(
                                  context,
                                  () => store.repository
                                      .setPlaceAlerts(place.id, on),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AddPlaceScreen()),
            ),
            icon: const Icon(Icons.add_location_alt_rounded),
            label: const Text('أضف مكان'),
          ),
        ),
      ],
    );
  }
}
