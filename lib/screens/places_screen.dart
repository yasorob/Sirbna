import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/flight.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/map_link.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/base_map.dart';
import '../widgets/brand_header.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/open_link.dart';
import '../widgets/option_row.dart';
import '../widgets/motion.dart';
import 'checks_screen.dart';
import 'history_screen.dart';
import 'place_editor.dart';

/// The family's places, and who came to them and left.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key, required this.showsHistory});

  final ValueNotifier<bool> showsHistory;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ValueListenableBuilder(
      valueListenable: showsHistory,
      builder: (context, history, _) => Column(
        children: [
          BrandHeader(title: s.places),
          Narrow(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Segments<bool>(
                options: [(false, s.places), (true, s.history)],
                picked: history,
                onPick: (on) => showsHistory.value = on,
              ),
            ),
          ),
          Expanded(
            child: TabFade(
              tab: history ? 1 : 0,
              child: history ? const HistoryScreen() : const _Places(),
            ),
          ),
        ],
      ),
    );
  }
}

class _Places extends StatelessWidget {
  const _Places();

  void _edit(BuildContext context, Place place) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => PlaceEditor(place: place)),
      );

  void _add(BuildContext context, FamilyStore store, [String? icon, String? name]) {
    final LatLng center =
        store.myPosition ?? store.me?.position ?? defaultCenter;
    _edit(
      context,
      Place(id: '', name: name ?? '', center: center, icon: icon),
    );
  }

  void _showGoogle(BuildContext context, S s) => showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(s.fromGoogle),
          content: Text(s.fromGoogleHow),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(s.close),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialog);
                openLink(context, Uri.https('www.google.com', '/maps'));
              },
              child: Text(s.openGoogle),
            ),
          ],
        ),
      );

  String _line(S s, FamilyStore store, Place place) {
    final names = [
      for (final m in store.members)
        if (store.placeOf(m)?.id == place.id) m.name,
    ];
    if (names.isNotEmpty) return s.hereNow(names.join(s.en ? ', ' : '، '));
    return place.alerts ? s.alertOn(place.alertOn) : s.noAlert;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final mayChange = store.can(Right.places);
    return Column(
      children: [
        Expanded(
          child: Narrow(child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              if (store.places.isEmpty) ...[
                EmptyFlight(text: s.placesEmpty),
                if (mayChange)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (icon, name) in s.placeIdeas)
                      ActionChip(
                        avatar: Icon(placeIcons[icon], color: palette.accent),
                        label: Text(name),
                        backgroundColor: palette.soft,
                        side: BorderSide.none,
                        onPressed: () => _add(context, store, icon, name),
                      ),
                  ],
                ),
              ],
              if (store.places.isNotEmpty)
              Appear(child: OptionGroup(inset: 76, children: [
              for (final place in store.places)
                    InkWell(
                      onTap: mayChange ? () => _edit(context, place) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: lookColor(place.color, 0),
                              foregroundColor: Colors.white,
                              child: Icon(placeIcon(place)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(place.name, style: text.titleMedium),
                                  Text(
                                    _line(s, store, place),
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Semantics(
                              label: s.alertsFor(place.name),
                              child: Switch(
                                value: place.alerts,
                                onChanged: !mayChange
                                    ? null
                                    : (on) => runOrExplain(
                                          context,
                                          () => store.repository
                                              .savePlace(place.withAlerts(on)),
                                        ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ])),
              if (store.places.isEmpty) const SizedBox(height: 20),
              Appear(order: 1, child: OptionGroup(children: [
              if (MapLinks.canBeShared && mayChange)
                OptionRow(
                  icon: Icons.travel_explore_rounded,
                  title: s.fromGoogle,
                  onTap: () => _showGoogle(context, s),
                ),
              if (store.places.isNotEmpty && store.members.length > 1)
                OptionRow(
                  icon: Icons.alarm_rounded,
                  title: s.checks,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChecksScreen(),
                    ),
                  ),
                ),
              ])),
            ],
          )),
        ),
        if (mayChange)
        Narrow(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: FilledButton.icon(
            onPressed: () => _add(context, store),
            icon: const Icon(Icons.add_location_alt_rounded),
            label: Text(s.addPlace),
          ),
        )),
      ],
    );
  }
}
