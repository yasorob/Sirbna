import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../theme.dart';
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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الأماكن')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const Text(
            'الأماكن مشتركة للعيلة كلها. نبلّغكم لما أحد يوصل أو يطلع.',
            style: TextStyle(color: SirbnaColors.slate, height: 1.6),
          ),
          const SizedBox(height: 14),
          for (final place in store.places)
            Card(
              elevation: 0,
              color: SirbnaColors.mist,
              child: ListTile(
                title: Text(
                  place.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('ضمن ${place.radius.round()} متر'),
                leading: IconButton(
                  tooltip: 'حذف ${place.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _confirmRemove(context, store, place),
                ),
                trailing: Switch(
                  value: place.alerts,
                  onChanged: (on) => runOrExplain(
                    context,
                    () => store.repository.setPlaceAlerts(place.id, on),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AddPlaceScreen()),
            ),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('أضف مكان'),
          ),
        ],
      ),
    );
  }
}
