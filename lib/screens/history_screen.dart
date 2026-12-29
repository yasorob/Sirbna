import 'package:flutter/material.dart';

import '../app.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/time_label.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  static DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);

  static String _dayLabel(DateTime at, DateTime now) {
    // Rounded, because a day can be 23 or 25 hours long.
    final days = (_day(now).difference(_day(at)).inHours / 24).round();
    if (days <= 0) return 'اليوم';
    if (days == 1) return 'أمس';
    return '${at.day}/${at.month}';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final events = store.events;
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        const BrandHeader(
          title: 'السجل',
          subtitle: 'مين وصل، ومين طلع، ومتى.',
        ),
        Expanded(
          child: events.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Text(
                      'لسا ما في شي. لما أحد يوصل مكان محفوظ أو يطلع منه، بيظهر هنا.',
                      textAlign: TextAlign.center,
                      style: text.bodyLarge
                          ?.copyWith(color: SirbnaColors.slate),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                  itemCount: events.length + 1,
                  itemBuilder: (context, i) {
                    if (i == events.length) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'نحفظ آخر ${FamilyStore.historyDays} يوم بس، وبعدها ينحذف.',
                          textAlign: TextAlign.center,
                          style: text.bodySmall,
                        ),
                      );
                    }
                    final event = events[i];
                    final newDay = i == 0 ||
                        _day(events[i - 1].at) != _day(event.at);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (newDay)
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 4),
                            child: Text(
                              _dayLabel(event.at, store.now),
                              style: text.titleMedium
                                  ?.copyWith(color: SirbnaColors.tealDark),
                            ),
                          ),
                        _EventRow(event: event),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event});

  final FamilyEvent event;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final arrived = event.type == EventType.arrived;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: arrived ? SirbnaColors.gold : SirbnaColors.breeze,
            foregroundColor: SirbnaColors.navy,
            child: Icon(
              arrived ? Icons.where_to_vote_rounded : Icons.logout_rounded,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.memberName, style: text.titleMedium),
                Text(
                  arrived
                      ? 'وصول إلى ${event.placeName}'
                      : 'خروج من ${event.placeName}',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
          Text(
            clockLabel(event.at),
            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
