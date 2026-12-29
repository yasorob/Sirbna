import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/time_label.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final events = store.events;
    return Scaffold(
      appBar: AppBar(title: const Text('السجل')),
      body: events.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'لسا ما في شي. لما أحد يوصل مكان محفوظ أو يطلع منه، بيظهر هنا.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: SirbnaColors.slate, height: 1.7),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: events.length + 1,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == events.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'نحفظ آخر ${FamilyStore.historyDays} يوم بس، وبعدها ينحذف.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: SirbnaColors.slate),
                    ),
                  );
                }
                final event = events[i];
                final arrived = event.type == EventType.arrived;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor:
                        arrived ? SirbnaColors.gold : SirbnaColors.breeze,
                    foregroundColor: SirbnaColors.navy,
                    child: Icon(arrived ? Icons.where_to_vote : Icons.logout),
                  ),
                  title: Text(
                    event.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${clockLabel(event.at)}، ${agoLabel(event.at, store.now)}',
                  ),
                );
              },
            ),
    );
  }
}
