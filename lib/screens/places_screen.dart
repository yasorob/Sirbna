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

/// The family's places over the map, which shows where they are. It follows the
/// finger, and a little of the map is always left.
class PlacesSheet extends StatelessWidget {
  const PlacesSheet({super.key, required this.showsHistory});

  /// How much of the map it covers when it opens.
  static const start = 0.58;

  final ValueNotifier<bool> showsHistory;

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        initialChildSize: start,
        minChildSize: 0.34,
        maxChildSize: 0.92,
        snap: true,
        snapSizes: const [start],
        builder: (context, scroll) => DecoratedBox(
          decoration: BoxDecoration(
            color: context.palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [
              BoxShadow(color: Color(0x2612304A), blurRadius: 18),
            ],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: PlacesScreen(showsHistory: showsHistory, scroll: scroll),
          ),
        ),
      );
}

/// The family's places, and who came to them and left.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key, required this.showsHistory, this.scroll});

  final ValueNotifier<bool> showsHistory;

  /// Of the sheet it lies on. Without one it is a page of its own.
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final onSheet = scroll != null;
    return ValueListenableBuilder(
      valueListenable: showsHistory,
      builder: (context, history, _) => Material(
        color: palette.surface,
        child: Column(
          children: [
            if (!onSheet) BrandHeader(title: s.places),
            Expanded(
              child: Narrow(
                child: CustomScrollView(
                  controller: scroll,
                  slivers: [
                    // Inside what scrolls, so that it can be pulled by it.
                    PinnedHeaderSliver(
                      child: ColoredBox(
                        color: palette.surface,
                        child: Column(
                          children: [
                            if (onSheet)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: palette.muted.withValues(alpha: 0.3),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                              child: Segments<bool>(
                                options: [(false, s.places), (true, s.history)],
                                picked: history,
                                onPick: (on) => showsHistory.value = on,
                              ),
                            ),
                            // What scrolls goes under a line, not into the
                            // switch.
                            if (scroll case final scroll?)
                              ListenableBuilder(
                                listenable: scroll,
                                builder: (context, _) => Divider(
                                  height: 1,
                                  color: scroll.hasClients && scroll.offset > 2
                                      ? palette.soft
                                      : Colors.transparent,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (history)
                      const HistoryScreen()
                    else
                      const SliverToBoxAdapter(child: _Places()),
                  ],
                ),
              ),
            ),
            if (!history && StoreScope.of(context).can(Right.places)) ...[
              Divider(height: 1, color: palette.line),
              const Narrow(child: _AddPlace()),
            ],
          ],
        ),
      ),
    );
  }
}

void _edit(BuildContext context, Place place) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlaceEditor(place: place)),
    );

void _add(
  BuildContext context,
  FamilyStore store, [
  String? icon,
  String? name,
]) {
  final LatLng center = store.myPosition ?? store.me?.position ?? defaultCenter;
  _edit(context, Place(id: '', name: name ?? '', center: center, icon: icon));
}

class _AddPlace extends StatelessWidget {
  const _AddPlace();

  @override
  Widget build(BuildContext context) => Padding(
        padding: Gaps.sheetBar,
        child: FilledButton.icon(
          onPressed: () => _add(context, StoreScope.read(context)),
          icon: const Icon(Icons.add_location_alt_rounded),
          label: Text(S.of(context).addPlace),
        ),
      );
}

class _Places extends StatelessWidget {
  const _Places();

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
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        avatar: Icon(placeIcons[icon], color: palette.muted),
                        label: Text(name),
                        backgroundColor: palette.soft,
                        side: BorderSide.none,
                        onPressed: () => _add(context, store, icon, name),
                      ),
                  ],
                ),
              ],
              if (store.places.isNotEmpty)
                Appear(
                  child: Column(
                    children: [
                      for (final (i, place) in store.places.indexed) ...[
                        if (i > 0)
                          Divider(height: 1, indent: 64, color: palette.line),
                        _PlaceRow(
                          place: place,
                          note: _line(s, store, place),
                          onTap: mayChange ? () => _edit(context, place) : null,
                          onAlerts: mayChange
                              ? () => runOrExplain(
                                    context,
                                    () => store.repository.savePlace(
                                      place.withAlerts(!place.alerts),
                                    ),
                                  )
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (MapLinks.canBeShared && mayChange)
                OptionRow(
                  isFlat: true,
                  icon: Icons.travel_explore_rounded,
                  title: s.fromGoogle,
                  onTap: () => _showGoogle(context, s),
                ),
              if (store.places.isNotEmpty && store.members.length > 1)
                OptionRow(
                  isFlat: true,
                  icon: Icons.alarm_rounded,
                  title: s.checks,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChecksScreen(),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}

/// A place, who is there, and a bell for its alerts.
class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.place,
    required this.note,
    required this.onTap,
    required this.onAlerts,
  });

  final Place place;
  final String note;
  final VoidCallback? onTap;
  final VoidCallback? onAlerts;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: lookColor(place.color, 0),
              foregroundColor: Colors.white,
              child: Icon(placeIcon(place)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
                  Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Semantics(
              toggled: place.alerts,
              child: IconButton(
                tooltip: s.alertsFor(place.name),
                style: IconButton.styleFrom(
                  backgroundColor: place.alerts ? palette.picked : palette.soft,
                  foregroundColor:
                      place.alerts ? palette.onPicked : palette.muted,
                  fixedSize: const Size.square(44),
                ),
                icon: Icon(
                  place.alerts
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_outlined,
                  size: 22,
                ),
                onPressed: onAlerts,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
