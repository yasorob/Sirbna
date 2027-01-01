import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app.dart';
import '../brand/looks.dart';
import '../brand/sirbna_logo.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/fold.dart';
import '../widgets/option_row.dart';
import '../widgets/base_map.dart';
import '../widgets/layout.dart';
import '../widgets/look_picker.dart';
import '../widgets/run_or_explain.dart';
import 'search_screen.dart';

/// Adds a place, or changes a saved one: where, what it's called, how it
/// looks and what it tells about.
///
/// The map moves under a fixed pin. The pin's tip marks the place.
class PlaceEditor extends StatefulWidget {
  const PlaceEditor({super.key, required this.place, this.note});

  final Place place;

  /// Something to know first, such as that the spot is only about right.
  final String? note;

  @override
  State<PlaceEditor> createState() => _PlaceEditorState();
}

class _PlaceEditorState extends State<PlaceEditor> {
  /// Keep the map and the fields as they are when the phone is turned.
  final _mapKey = GlobalKey();
  final _fields = GlobalKey();
  final _map = MapController();
  late final _name = TextEditingController(text: widget.place.name);
  late LatLng _center = widget.place.center;
  late double _radius = widget.place.radius;
  late String? _icon = widget.place.icon;
  IconGroup? _group;
  late int _color = widget.place.color ?? 0;
  late bool _alerts = widget.place.alerts;
  late AlertOn _alertOn = widget.place.alertOn;
  String? _error;
  bool _saving = false;

  bool get _isNew => widget.place.id.isEmpty;

  /// Until someone picks one, the icon follows the name.
  String get _shownIcon => _icon ?? guessPlaceIcon(_name.text);

  @override
  void dispose() {
    _name.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final done = await runOrExplain(context, action);
    if (done) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = S.of(context).needPlaceName);
      return;
    }
    final repository = StoreScope.read(context).repository;
    await _run(
      () => repository.savePlace(
        Place(
          id: widget.place.id,
          name: name,
          center: _center,
          radius: _radius,
          alerts: _alerts,
          alertOn: _alertOn,
          icon: _shownIcon,
          color: _color,
        ),
      ),
    );
  }

  Future<void> _search() async {
    final found = await Navigator.of(context).push(
      MaterialPageRoute<Object>(
        builder: (_) => SearchScreen(near: _center, onlyPlaces: true),
      ),
    );
    if (found is! FoundPlace || !mounted) return;
    _map.move(found.position, 17);
    setState(() {
      _center = found.position;
      if (_name.text.trim().isEmpty) {
        _name.text = found.name.length > 40
            ? found.name.substring(0, 40)
            : found.name;
      }
    });
  }

  Future<void> _delete() async {
    final s = S.of(context);
    final repository = StoreScope.read(context).repository;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deletePlace(widget.place.name)),
        content: Text(s.deletePlaceNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !mounted) return;
    await _run(() => repository.removePlace(widget.place.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final color = lookColors[_color % lookColors.length];
    final height = MediaQuery.sizeOf(context).height;
    final shownGroup = _group ?? iconGroupOf(_shownIcon);
    final map = KeyedSubtree(
      key: _mapKey,
      child: Stack(
              alignment: Alignment.center,
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    maxZoom: maxMapZoom,
                    backgroundColor: palette.map,
                    initialCenter: _center,
                    initialZoom: 17,
                    onPositionChanged: (camera, byHand) {
                      if (byHand) setState(() => _center = camera.center);
                    },
                  ),
                  children: [
                    const BrandTiles(),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: _center,
                          radius: _radius,
                          useRadiusInMeter: true,
                          color: color.withValues(alpha: 0.18),
                          borderColor: color,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  ],
                ),
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 76),
                    child: Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        SirbnaPin(
                          height: 76,
                          color: color,
                          solid: true,
                          raised: true,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 13),
                          child: Icon(
                            placeIcons[_shownIcon],
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Positioned(bottom: 0, left: 0, child: MapCredit()),
              ],
            ),
    );
    final fields = Column(
      key: _fields,
      children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              children: [
                if (widget.note case final note?)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.soft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(note, style: text.titleSmall),
                  ),
                if (widget.note == null) Text(s.moveMap, style: text.bodySmall),
                const SizedBox(height: 12),
                // Not for a place that came with its name.
                if (_isNew && widget.place.name.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final (icon, name) in s.placeIdeas)
                          ActionChip(
                            label: Text(name),
                            backgroundColor: palette.soft,
                            side: BorderSide.none,
                            onPressed: () => setState(() {
                              _name.text = name;
                              _icon = icon;
                              _group = null;
                              _error = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _name,
                  inputFormatters: [LengthLimitingTextInputFormatter(40)],
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(
                    labelText: s.placeName,
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 24),
                Raised(
                  child: Column(
                    children: [
                      Fold(
                        isFlat: true,
                        icon: placeIcons[_shownIcon],
                        title: s.iconAndColor,
                        children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final group in IconGroup.values)
                      ChoiceChip(
                        label: Text(s.iconGroup(group)),
                        selected: group == shownGroup,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _group = group),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                IconPicker(
                  icons: placeIconGroups[shownGroup]!,
                  picked: _shownIcon,
                  color: color,
                  onPick: (icon) => setState(() => _icon = icon),
                ),
                _Title(s.color),
                ColorPicker(
                  picked: _color,
                  onPick: (i) => setState(() => _color = i),
                ),
                        ],
                      ),
                      Divider(height: 1, color: palette.line),
                      Fold(
                        isFlat: true,
                        icon: Icons.notifications_rounded,
                        title: s.tellUs,
                        note: _alerts ? s.alertOn(_alertOn) : s.noAlert,
                        children: [
                RadioGroup<AlertOn?>(
                  groupValue: _alerts ? _alertOn : null,
                  onChanged: (on) => setState(() {
                    _alerts = on != null;
                    if (on != null) _alertOn = on;
                  }),
                  child: Column(
                    children: [
                      for (final on in [...AlertOn.values, null])
                        RadioListTile<AlertOn?>(
                          contentPadding: EdgeInsets.zero,
                          value: on,
                          title: Text(on == null ? s.noAlert : s.alertOn(on)),
                        ),
                    ],
                  ),
                ),
                        ],
                      ),
                      Divider(height: 1, color: palette.line),
                      Fold(
                        isFlat: true,
                        icon: Icons.radar_rounded,
                        title: s.radius(_radius.round()),
                        children: [
                Slider(
                  value: _radius,
                  min: 100,
                  max: 500,
                  divisions: 8,
                  label: '${_radius.round()}',
                  onChanged: (v) => setState(() => _radius = v),
                ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(s.savePlace),
              ),
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? s.newPlace : s.editPlace),
        actions: [
          IconButton(
            tooltip: s.searchSpot,
            icon: const Icon(Icons.search_rounded),
            onPressed: _saving ? null : _search,
          ),
          if (!_isNew)
            IconButton(
              tooltip: s.delete,
              color: palette.danger,
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: isWide(context)
          ? Row(
              children: [
                Expanded(child: map),
                Expanded(child: fields),
              ],
            )
          : Column(
              children: [
                SizedBox(height: (height * 0.34).clamp(180, 380), child: map),
                Expanded(child: fields),
              ],
            ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}
