import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';
import '../widgets/round_action.dart';
import '../widgets/run_or_explain.dart';
import 'place_editor.dart';
import 'plan_sheets.dart';
import 'search_screen.dart';

/// What lies at the bottom of the map, or next to it on a wide screen.
class MapPanel extends StatelessWidget {
  const MapPanel({
    super.key,
    required this.isSide,
    this.hasHandle = false,
    required this.child,
  });

  final bool isSide;

  /// Brings its own room at the top.
  final bool hasHandle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Container(
      width: double.infinity,
      height: isSide ? double.infinity : null,
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: isSide
            ? null
            : const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [BoxShadow(color: Color(0x2612304A), blurRadius: 18)],
      ),
      padding: isSide
          ? EdgeInsets.fromLTRB(16, padding.top + 10, 16, padding.bottom + 10)
          : EdgeInsets.fromLTRB(
              20,
              hasHandle ? 2 : 20,
              20,
              padding.bottom + 16,
            ),
      // So that taps in here show.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

/// A spot on the map, and what to do with it.
class SpotCard extends StatelessWidget {
  const SpotCard({
    super.key,
    required this.spot,
    required this.isSide,
    required this.onClose,
    this.onNearby,
  });

  final FoundPlace spot;
  final bool isSide;
  final VoidCallback onClose;

  /// Looks for a kind of place around the spot.
  final ValueChanged<Nearby>? onNearby;

  Future<void> _copy(BuildContext context) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final at = spot.position;
    await Clipboard.setData(
      ClipboardData(
        text: '${Uri.https('www.google.com', '/maps/search/', {
              'api': '1',
              'query': '${at.latitude},${at.longitude}',
            })}',
      ),
    );
    messenger.showSnackBar(SnackBar(content: Text(s.linkCopied)));
  }

  Future<void> _send(BuildContext context, FamilyStore store) async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sent = await runOrExplain(
      context,
      () => store.repository
          .sendMessage(spot.name, position: spot.position),
    );
    if (sent) messenger.showSnackBar(SnackBar(content: Text(s.sentToFamily)));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final me = store.myPosition ?? store.me?.position;
    return MapPanel(
      isSide: isSide,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: palette.soft,
                  foregroundColor: palette.accent,
                  child: Icon(foundIcon(spot.icon)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spot.name.isEmpty ? s.thisSpot : spot.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleLarge,
                      ),
                      if (spot.address.isNotEmpty)
                        Text(spot.address, style: text.bodyMedium),
                      if (me != null)
                        Text(
                          s.distance(metersBetween(me, spot.position)),
                          style: text.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: s.close,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: onClose,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoundAction(
                  icon: Icons.directions_rounded,
                  label: s.directions,
                  onTap: () => openLink(context, directionsLink(spot.position)),
                ),
                RoundAction(
                  icon: Icons.navigation_rounded,
                  label: s.onMyWay,
                  onTap: () => goThere(context, spot: spot),
                ),
                RoundAction(
                  icon: Icons.flag_rounded,
                  label: s.meetHere,
                  onTap: store.can(Right.meet)
                      ? () => planMeetup(context, spot: spot)
                      : null,
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoundAction(
                  icon: Icons.forum_rounded,
                  label: s.sendToFamily,
                  onTap: () => _send(context, store),
                ),
                RoundAction(
                  icon: Icons.bookmark_add_rounded,
                  label: s.saveAsPlace,
                  onTap: !store.can(Right.places)
                      ? null
                      : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PlaceEditor(
                        place: Place(
                          id: '',
                          name: spot.name.length > 40
                              ? spot.name.substring(0, 40)
                              : spot.name,
                          center: spot.position,
                          icon: placeIcons.containsKey(spot.icon) &&
                                  spot.icon != 'pin'
                              ? spot.icon
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
                RoundAction(
                  icon: Icons.link_rounded,
                  label: s.copyLink,
                  onTap: () => _copy(context),
                ),
              ],
            ),
            if (onNearby case final onNearby?) ...[
              const SizedBox(height: 12),
              NearbyRow(title: s.aroundHere, onPick: onNearby),
            ],
          ],
        ),
      ),
    );
  }
}

/// Everything of one kind around here, the closest first.
class NearbyCard extends StatelessWidget {
  const NearbyCard({
    super.key,
    required this.kind,
    this.near,
    this.from,
    required this.found,
    required this.isSide,
    required this.onPick,
    required this.onRetry,
    required this.onClose,
  });

  final Nearby kind;

  /// Whom or what they are close to.
  final String? near;

  /// Where the distances count from.
  final LatLng? from;

  /// Null while looking.
  final ({List<FoundPlace> places, bool failed})? found;
  final bool isSide;
  final ValueChanged<FoundPlace> onPick;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final from = this.from;
    final found = this.found;
    final list = found == null
        ? const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          )
        : found.failed
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.searchFailed, textAlign: TextAlign.center),
                  TextButton(onPressed: onRetry, child: Text(s.tryAgain)),
                ],
              )
            : found.places.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(s.noneNearby, style: text.bodyLarge),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final place in found.places)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: palette.soft,
                            foregroundColor: palette.accent,
                            child: Icon(foundIcon(kind.icon), size: 20),
                          ),
                          title: Text(
                            place.name.isEmpty ? s.nearby(kind) : place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium,
                          ),
                          subtitle: Text(
                            [
                              if (from != null)
                                s.km(metersBetween(from, place.position)),
                              if (place.address.isNotEmpty) place.address,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall,
                          ),
                          onTap: () => onPick(place),
                        ),
                    ],
                  );
    return MapPanel(
      isSide: isSide,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.nearby(kind), style: text.titleLarge),
                    if (near case final near?)
                      Text(
                        near,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.close,
                icon: const Icon(Icons.close_rounded),
                onPressed: onClose,
              ),
            ],
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: isSide
                    ? double.infinity
                    : MediaQuery.sizeOf(context).height * 0.28,
              ),
              child: list,
            ),
          ),
        ],
      ),
    );
  }
}

/// The family in one line, for when the map has the whole screen.
class FamilyStrip extends StatelessWidget {
  const FamilyStrip({super.key, required this.store, required this.onPick});

  final FamilyStore store;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 62,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          children: [
            for (final (i, member) in store.members.indexed)
              if (member.position != null ||
                  (member.isMe && store.myPosition != null))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Material(
                    color: palette.surface,
                    elevation: 2,
                    shadowColor: const Color(0x6612304A),
                    borderRadius: BorderRadius.circular(28),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(28),
                      onTap: () => onPick(member.id),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          6,
                          5,
                          16,
                          5,
                        ),
                        child: Row(
                          children: [
                            MemberAvatar(
                              member: member,
                              color: lookColor(member.color, i),
                              radius: 19,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              member.isMe ? S.of(context).me : member.name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

