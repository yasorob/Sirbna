import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../data/map_link.dart';
import '../data/place_search.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';
import '../widgets/member_pin.dart';
import '../widgets/open_link.dart';

/// Finds the family, their places, and anything else on the map.
///
/// Returns a [Member] or a [FoundPlace], whichever was picked.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.near, this.onlyPlaces = false});

  /// Where the map is.
  final LatLng near;

  /// For finding a spot to save, where people make no sense.
  final bool onlyPlaces;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  /// What was found lately, until the app closes. Nothing is stored.
  static final _recent = <FoundPlace>[];

  final _text = TextEditingController();
  Timer? _typing;
  List<FoundPlace> _found = const [];
  bool _busy = false;
  bool _failed = false;

  /// It failed because a browser can't open such a link.
  bool _shortLink = false;
  int _round = 0;

  String get _words => _text.text.trim();

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _typing?.cancel();
    final enough = _words.length >= 2;
    setState(() {
      _busy = enough;
      _failed = false;
      if (!enough) _found = const [];
    });
    _round++;
    if (enough) _typing = Timer(const Duration(milliseconds: 450), _search);
  }

  Future<void> _search() async {
    final round = ++_round;
    if (_words.length < 2) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final s = S.of(context);
    var found = const <FoundPlace>[];
    var failed = false;
    var isShort = false;
    try {
      if (MapLinks.find(_words) != null) {
        // A link from a map app was pasted.
        final spot = await MapLinks.shared.open(_words);
        final position = spot.position;
        if (position != null) {
          found = [
            FoundPlace(
              name: spot.name.isEmpty ? s.fromLink : spot.name,
              position: position,
              address: spot.isExact ? '' : s.aboutHere,
            ),
          ];
        }
      } else {
        found = await PlaceSearch.shared.find(
          _words,
          near: widget.near,
          english: s.en,
        );
      }
    } on SearchFailed {
      failed = true;
    } on MapLinkFailed catch (e) {
      failed = true;
      isShort = e.isShort;
    }
    // Something else was typed meanwhile.
    if (!mounted || round != _round) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _shortLink = isShort;
      _found = [
        for (final place in found)
          if (place.name.isNotEmpty) place,
      ];
    });
  }

  void _pick(FoundPlace place) {
    _recent
      ..removeWhere((p) => p.position == place.position)
      ..insert(0, place);
    if (_recent.length > 6) _recent.removeLast();
    Navigator.pop(context, place);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final words = _words.toLowerCase();
    bool matches(String name) => name.toLowerCase().contains(words);
    final people = widget.onlyPlaces || words.isEmpty
        ? const <(int, Member)>[]
        : [
            for (final (i, m) in store.members.indexed)
              if (matches(m.name) && (m.position != null || m.isMe)) (i, m),
          ];
    final saved = widget.onlyPlaces
        ? const <Place>[]
        : store.places.where((p) => words.isEmpty || matches(p.name)).toList();
    final nothing = words.length >= 2 &&
        !_busy &&
        !_failed &&
        people.isEmpty &&
        saved.isEmpty &&
        _found.isEmpty;
    return Scaffold(
      body: SafeArea(
        child: Narrow(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 16, 4),
                child: Row(
                  children: [
                    const BackButton(),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onChanged: _onChanged,
                        onSubmitted: (_) {
                          _typing?.cancel();
                          _search();
                        },
                        decoration: InputDecoration(
                          hintText:
                              widget.onlyPlaces ? s.searchSpot : s.searchMap,
                          suffixIcon: words.isEmpty
                              ? const Icon(Icons.search_rounded)
                              : IconButton(
                                  tooltip: s.clear,
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    _text.clear();
                                    _onChanged('');
                                  },
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 3,
                child: _busy ? const LinearProgressIndicator() : null,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (words.isEmpty && _recent.isNotEmpty) ...[
                      _Title(s.recent),
                      for (final place in _recent) _placeRow(store, s, place),
                    ],
                    for (final (i, member) in people)
                      ListTile(
                        leading: MemberAvatar(
                          member: member,
                          color: lookColor(member.color, i),
                        ),
                        title: Text(
                          member.isMe ? s.mine(member.name) : member.name,
                          style: text.titleMedium,
                        ),
                        onTap: () => Navigator.pop(context, member),
                      ),
                    if (saved.isNotEmpty) ...[
                      if (words.isEmpty) _Title(s.places),
                      for (final place in saved)
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: lookColor(place.color, 0),
                            foregroundColor: Colors.white,
                            child: Icon(placeIcon(place), size: 20),
                          ),
                          title: Text(place.name, style: text.titleMedium),
                          subtitle: _away(store, s, place.center),
                          onTap: () => Navigator.pop(
                            context,
                            FoundPlace(
                              name: place.name,
                              position: place.center,
                              icon: place.icon ?? guessPlaceIcon(place.name),
                            ),
                          ),
                        ),
                    ],
                    if (words.isNotEmpty)
                      for (final place in _found) _placeRow(store, s, place),
                    if (_failed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Column(
                          children: [
                            Text(
                              _shortLink ? s.shortLink : s.searchFailed,
                              textAlign: TextAlign.center,
                              style: text.bodyLarge,
                            ),
                            if (!_shortLink)
                              TextButton(
                                onPressed: _search,
                                child: Text(s.tryAgain),
                              ),
                          ],
                        ),
                      ),
                    if (nothing)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          s.nothingFound,
                          textAlign: TextAlign.center,
                          style: text.bodyLarge
                              ?.copyWith(color: palette.muted),
                        ),
                      ),
                    // It knows far more shops than the free map does.
                    if (words.length >= 2 && !_busy && MapLinks.find(_words) == null)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: palette.soft,
                          foregroundColor: palette.accent,
                          child: const Icon(Icons.travel_explore_rounded, size: 20),
                        ),
                        title: Text(s.searchGoogle, style: text.titleMedium),
                        subtitle: MapLinks.canBeShared
                            ? Text(s.thenShare)
                            : null,
                        onTap: () =>
                            openLink(context, googleSearchLink(_words)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _away(FamilyStore store, S s, LatLng position) {
    final me = store.myPosition ?? store.me?.position;
    if (me == null) return null;
    return Text(s.distance(metersBetween(me, position)));
  }

  Widget _placeRow(FamilyStore store, S s, FoundPlace place) {
    final me = store.myPosition ?? store.me?.position;
    final palette = context.palette;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: palette.soft,
        foregroundColor: palette.accent,
        child: Icon(foundIcon(place.icon), size: 20),
      ),
      title: Text(place.name, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(
        [
          if (me != null) s.distance(metersBetween(me, place.position)),
          if (place.address.isNotEmpty) place.address,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _pick(place),
    );
  }
}

double metersBetween(LatLng a, LatLng b) =>
    const Distance(roundResult: false).as(LengthUnit.Meter, a, b);

IconData foundIcon(String icon) => placeIcons[icon] ?? Icons.place_rounded;

/// The kinds of places to look for around someone, or around a pin.
class NearbyRow extends StatelessWidget {
  const NearbyRow({super.key, required this.title, required this.onPick});

  final String title;
  final ValueChanged<Nearby> onPick;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              spacing: 8,
              children: [
                for (final kind in Nearby.values)
                  NearbyChip(kind: kind, isSoft: true, onTap: () => onPick(kind)),
              ],
            ),
          ),
        ],
      );
}

class NearbyChip extends StatelessWidget {
  const NearbyChip({
    super.key,
    required this.kind,
    required this.onTap,
    this.isOn = false,
    this.isSoft = false,
  });

  final Nearby kind;
  final VoidCallback onTap;
  final bool isOn;

  /// On a card, instead of over the map.
  final bool isSoft;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = isOn ? palette.onAccent : palette.ink;
    return Material(
      color: isOn
          ? palette.accent
          : isSoft
              ? palette.soft
              : palette.surface,
      elevation: isSoft ? 0 : 1.5,
      shadowColor: const Color(0x6612304A),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                foundIcon(kind.icon),
                size: 19,
                color: isOn ? palette.onAccent : palette.accent,
              ),
              const SizedBox(width: 7),
              Text(
                S.of(context).nearby(kind),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: ink, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 10),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: context.palette.accent),
        ),
      );
}
