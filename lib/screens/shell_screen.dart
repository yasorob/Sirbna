import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/alert_player.dart';
import '../data/app_settings.dart';
import '../data/background_watch.dart';
import '../data/call_controller.dart';
import '../data/call_keeper.dart';
import '../data/family_repository.dart';
import '../data/family_store.dart';
import '../data/home_widgets.dart';
import '../data/map_link.dart';
import '../data/models.dart';
import '../data/place_search.dart';
import '../data/update_check.dart';
import '../data/watch_news.dart' show isWarning;
import '../data/widget_people.dart';
import '../l10n/strings.dart';
import '../widgets/base_map.dart';
import '../widgets/layout.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/side_bar.dart';
import '../widgets/update_bar.dart';
import '../widgets/motion.dart';
import 'account_screen.dart';
import 'arrival_sheet.dart';
import 'call_screen.dart';
import 'chat_screen.dart';
import 'map_screen.dart';
import 'place_editor.dart';
import 'places_screen.dart';
import 'plan_sheets.dart';
import 'reply_sheet.dart';
import 'sos_alert_screen.dart';
import 'sos_screen.dart';

/// The tabs, plus what can appear over any of them: calls for help, voice
/// calls, questions, messages and arrivals.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  /// The tabs around [context], for what can lead to the map.
  static ShellScreenState? around(BuildContext context) => switch (context) {
        StatefulElement(state: final ShellScreenState shell) => shell,
        _ => context.findAncestorStateOfType<ShellScreenState>(),
      };

  @override
  State<ShellScreen> createState() => ShellScreenState();
}

class ShellScreenState extends State<ShellScreen>
    with WidgetsBindingObserver {
  static const _chatTab = 1;

  final _subscriptions = <StreamSubscription<Object?>>[];
  late final FamilyStore _store = StoreScope.read(context);
  late final AppSettings _settings = AppScope.read(context);
  late final AlertPlayer _alerts = AppScope.alertsOf(context);
  late final CallController _calls = CallScope.read(context);
  final _mapKey = GlobalKey<MapScreenState>();

  /// Keeps every page as it is when the phone is turned.
  final _pagesKey = GlobalKey();
  int _tab = 0;

  /// The map has the whole screen.
  bool _fullMap = false;
  bool _sosOpen = false;
  bool _sheetOpen = false;
  bool _callOpen = false;

  /// The call goes on, and a bar stands for its page.
  bool _callSmall = false;
  final _updates = UpdateCheck();
  Timer? _widgetTimer;
  bool _hasWidgets = false;
  late final BackgroundWatch _watch = AppScope.watchOf(context);

  S get _s => S(_settings.isEnglish);

  @override
  void initState() {
    super.initState();
    _subscriptions
      ..add(_store.alerts.listen(_onEvent))
      ..add(_store.incoming.listen(_onMessage))
      ..add(_calls.missed.listen(_onMissed));
    unawaited(_takeWidgetTap());
    unawaited(_takeShared());
    _store
      ..addListener(_showSos)
      ..addListener(_leaveWhenOut)
      ..addListener(_showWidgets);
    _calls.addListener(_onCall);
    CallKeeper.listen(() => unawaited(_calls.hangUp()));
    HomeWidgets.listen(() => unawaited(_takeWidgetTap()));
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _calls.start();
      await _store.start();
      if (!mounted) return;
      // First, so that sharing the location needs no notification of its own.
      _watch.server = _store.repository;
      await _watch.start(_store.repository.registerDevice);
      await _store.shareMyLocation();
      await _alerts.start();
      unawaited(_startRoute());
      await _takeWidgetTap();
      await _watch.check();
      await _updates.check();
      await _findWidgets();
    });
  }

  @override
  void dispose() {
    debugPrint('Shell ${identityHashCode(this)} is gone');
    WidgetsBinding.instance.removeObserver(this);
    _store
      ..removeListener(_showSos)
      ..removeListener(_leaveWhenOut)
      ..removeListener(_showWidgets)
      ..chatOpen = false;
    _calls.removeListener(_onCall);
    unawaited(_calls.stop());
    unawaited(CallKeeper.hide());
    unawaited(_alerts.stopRinging());
    if (_store.status == StoreStatus.noFamily) unawaited(_watch.stop());
    _updates.dispose();
    _widgetTimer?.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inFront = state == AppLifecycleState.resumed;
    _alerts.inFront = inFront;
    _watch.inFront = inFront;
    _store.inFront = inFront;
    _store.chatOpen = inFront && _tab == _chatTab;
    if (!inFront) return;
    unawaited(_alerts.clear(AlertKind.chat));
    unawaited(_alerts.clear(AlertKind.place));
    unawaited(_alerts.clear(AlertKind.call));
    unawaited(_alerts.clear(AlertKind.sos));
    if (_calls.phase == CallPhase.incoming) unawaited(_alerts.ring());
    unawaited(_watch.check());
    unawaited(_store.recheckLocation());
    unawaited(_store.refresh());
    unawaited(_updates.check());
    unawaited(_findWidgets());
    unawaited(_takeWidgetTap());
    unawaited(_takeShared());
  }

  void _open(int tab) {
    // A message about the chat would cover the field to answer in.
    ScaffoldMessenger.of(context).clearSnackBars();
    // The keyboard would lie over the tabs, and over the next page.
    FocusManager.instance.primaryFocus?.unfocus();
    if (tab != 0) _mapKey.currentState?.expand(false);
    setState(() => _tab = tab);
    _store.chatOpen = tab == _chatTab;
  }

  void _showOnMap(FamilyMessage message) {
    final position = message.position;
    if (position == null) return;
    _open(0);
    final label = message.text ?? '';
    _mapKey.currentState?.showSpot(
      FoundPlace(
        name: label.isEmpty ? message.memberName : label,
        position: position,
      ),
    );
  }

  void showMember(String memberId) {
    if (!mounted) return;
    _open(0);
    _mapKey.currentState?.showMember(memberId);
  }

  /// Food, coffee and the rest, around someone.
  void showNear(String memberId, Nearby kind) {
    if (!mounted) return;
    _open(0);
    _mapKey.currentState?.showNear(memberId, kind);
  }

  void openPlaces() {
    _history.value = false;
    _open(2);
  }

  /// Who came and went, next to the places themselves.
  void openHistory() {
    _history.value = true;
    _open(2);
  }

  final _history = ValueNotifier(false);

  /// The chat with one person, or with everyone.
  void openChat(String? withId) {
    if (!mounted) return;
    _store.chatWith = withId;
    _open(_chatTab);
  }

  /// Once this phone is out of the family, no page or question about it may
  /// stay on top of the welcome screen.
  void _leaveWhenOut() {
    if (mounted && _store.status == StoreStatus.noFamily) {
      // Another family is another question.
      AppScope.read(context).routeTold = false;
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// The day route is on from the start. Nobody is followed without knowing:
  /// it begins with these words, and with a way to say no.
  Future<void> _startRoute() async {
    final settings = AppScope.read(context);
    if (settings.routeTold || !await _isReady()) return;
    final me = _store.me;
    if (me == null || _sosOpen) return;
    if (!me.sharesRoute) {
      try {
        await _store.repository.setRouteSharing(true);
      } on FamilyException {
        return; // The next start tries again.
      }
      if (!mounted) return;
    }
    settings.routeTold = true;
    if (me.sharesRoute) return;
    final stop = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final s = S.of(context);
        final text = Theme.of(context).textTheme;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.route_rounded,
                  size: 44,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  s.routeIsOn,
                  textAlign: TextAlign.center,
                  style: text.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  s.routeIsOnNote,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(s.ok),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(s.stopForMe),
                ),
              ],
            ),
          ),
        );
      },
    );
    if ((stop ?? false) && mounted) {
      await runOrExplain(
        context,
        () => _store.repository.setRouteSharing(false),
      );
    }
  }

  // Home screen widgets -------------------------------------------------------

  Future<void> _findWidgets() async {
    _hasWidgets = await HomeWidgets.any();
    if (mounted) _showWidgets();
  }

  /// Once things have settled, not on every change.
  void _showWidgets() {
    if (!_hasWidgets || _store.members.isEmpty) return;
    _widgetTimer ??= Timer(const Duration(seconds: 2), () {
      _widgetTimer = null;
      if (!mounted || _store.members.isEmpty) return;
      unawaited(
        HomeWidgets.showFamily(
          _store.family?.name ?? '',
          widgetPeopleOf(_s, _store),
          photos: {for (final m in _store.members) m.id: m.photo},
        ),
      );
      unawaited(HomeWidgets.showLines(widgetLinesOf(_s, _store)));
    });
  }

  Future<void> _takeWidgetTap() async {
    // One that is being closed, or still behind something, must leave it for
    // the one that comes to the front. Coming to the front asks again.
    if (!mounted || !_isInFront) return;
    final tapped = await HomeWidgets.takeTap();
    if (tapped == null) return;
    debugPrint('Took ${tapped.host} ${identityHashCode(this)}');
    await openTap(tapped);
    if (!mounted) await HomeWidgets.giveBack(tapped);
  }

  /// Whether the family is there. A tap may have just opened the app.
  Future<bool> _isReady() async {
    for (var i = 0; i < 40 && mounted && _store.members.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return mounted && _store.members.isNotEmpty;
  }

  bool get _isInFront => switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed => true,
        _ => false,
      };

  Future<void> _takeShared() async {
    final text = await HomeWidgets.takeShared();
    if (text != null && await _isReady()) await saveShared(text);
  }

  /// Opens a place that was shared from a map app, ready to be saved.
  Future<void> saveShared(String text) async {
    if (!_store.can(Right.places)) {
      _show(_s.error(FamilyError.notAllowed));
      return;
    }
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    _open(2);
    final waiting = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 24),
            Expanded(child: Text(S.of(context).openingLink)),
          ],
        ),
      ),
    );
    unawaited(navigator.push(waiting));
    SharedSpot? spot;
    var problem = _s.noMapLink;
    try {
      spot = await MapLinks.shared.open(text);
    } on NoMapLink {
      spot = null;
    } on MapLinkFailed {
      problem = _s.linkFailed;
    }
    if (!mounted) return;
    // Only this: a call for help may have come up over it.
    if (waiting.isActive) navigator.removeRoute(waiting);
    if (spot == null) {
      _show(problem);
      return;
    }
    final position = spot.position;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => PlaceEditor(
          place: Place(
            id: '',
            name: spot!.name,
            center: position ??
                _store.myPosition ??
                _store.me?.position ??
                defaultCenter,
          ),
          note: position == null
              ? _s.spotUnknown
              : spot.isExact
                  ? null
                  : _s.spotAbout,
        ),
      ),
    );
  }

  /// Opens what a widget or a notification stands for.
  Future<void> openTap(Uri uri) async {
    final ready = await _isReady();
    // The tap comes a moment before the app is in front again, when nothing is
    // drawn yet.
    for (var i = 0; i < 20 && mounted && !_isInFront; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    debugPrint('Tapped ${uri.host}: $ready, in front: $_isInFront');
    if (!ready || !mounted) return;
    if (uri.host == 'call') {
      final id = uri.queryParameters['id'];
      if (_calls.isBusy) {
        if (!_callOpen) _openCall();
      } else if (id != null && _store.memberById(id) != null) {
        await _calls.call(id);
      }
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (uri.host) {
      case 'sos':
        openSos(context);
      case 'member':
        final id = uri.queryParameters['id'];
        if (id != null) showMember(id);
      case 'chat':
        openChat(null);
      case 'way':
        await goThere(context);
      case 'meet' when _store.plans.meetup == null && !_store.can(Right.meet):
        _show(_s.error(FamilyError.notAllowed));
      case 'meet':
        await (_store.plans.meetup == null
            ? planMeetup(context)
            : showMeetup(context));
      default:
        _open(0);
    }
  }

  // Calls for help ------------------------------------------------------------

  /// Shows one call at a time. Closing it closes it for good on this phone.
  Future<void> _showSos() async {
    if (_sosOpen || !mounted) return;
    final call = _store.pendingSos.firstOrNull;
    if (call == null) return;
    _sosOpen = true;
    unawaited(
      _alerts.show(
        AlertKind.sos,
        _s.sosFrom(call.memberName),
        _s.sosCallNow,
      ),
    );
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => SosAlertScreen(message: call),
      ),
    );
    _sosOpen = false;
    unawaited(_alerts.clear(AlertKind.sos));
    await _store.dismissSos(call.id);
  }

  // Voice calls ---------------------------------------------------------------

  /// Android keeps a call going behind other apps only while it has a
  /// notification.
  void _keepCall() {
    if (!_calls.isBusy || !_calls.isOpen) {
      unawaited(CallKeeper.hide());
      _kept = null;
      return;
    }
    final now = (_calls.otherId, _calls.phase);
    if (now == _kept) return;
    _kept = now;
    unawaited(
      CallKeeper.show(
        name: _store.memberById(_calls.otherId)?.name ?? '',
        line: switch (_calls.phase) {
          CallPhase.outgoing => _s.calling,
          CallPhase.connecting => _s.connecting,
          _ => _s.callOn,
        },
        end: _s.hangUp,
        channel: _s.channelCallOn,
        since: _calls.connectedAt,
      ),
    );
  }

  (String?, CallPhase)? _kept;

  void _openCall() {
    setState(() => _callSmall = false);
    unawaited(_onCall());
  }

  Future<void> _onCall() async {
    _keepCall();
    if (_calls.phase == CallPhase.incoming) {
      unawaited(_alerts.ring());
      if (!_alerts.inFront) {
        final name = _store.memberById(_calls.otherId)?.name ?? '';
        unawaited(_alerts.show(AlertKind.call, _s.callFrom(name), _s.appName));
      }
    } else {
      unawaited(_alerts.stopRinging());
      unawaited(_alerts.clear(AlertKind.call));
    }
    if (!mounted) return;
    if (_callSmall) {
      if (_calls.isBusy) return;
      setState(() => _callSmall = false);
      _calls.close();
      _show(_s.callEnded);
      return;
    }
    if (_callOpen || _calls.phase == CallPhase.none) return;
    _callOpen = true;
    // Nothing may cover the buttons to answer with.
    ScaffoldMessenger.of(context).clearSnackBars();
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const CallScreen(),
      ),
    );
    _callOpen = false;
    if (!mounted || !_calls.isBusy) return;
    if (_calls.phase == CallPhase.incoming) {
      unawaited(_onCall());
    } else {
      setState(() => _callSmall = true);
    }
  }

  Future<void> _onMissed(CallInfo call) async {
    // When the app has just opened, the names may still be on their way.
    for (var i = 0; i < 5 && mounted && _store.members.isEmpty; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted) return;
    final name = _store.memberById(call.otherId)?.name;
    final told = _settings.toldMissed;
    while (mounted && _callOpen) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted || name == null || (told != null && !call.at.isAfter(told))) return;
    _settings.toldMissed = call.at;
    if (_alerts.inFront) {
      _show(
        _s.missedCall(name),
        action: SnackBarAction(
          label: _s.callBack,
          onPressed: () => unawaited(_calls.call(call.otherId)),
        ),
      );
    } else {
      unawaited(_alerts.show(AlertKind.call, _s.missedCall(name), _s.appName));
    }
  }

  // Chat and arrivals ---------------------------------------------------------

  void _onMessage(FamilyMessage message) {
    if (!mounted || message.kind == MessageKind.sos) return;
    final text = _s.messageLine(message);
    if (text.isEmpty) return;
    final system = message.kind == MessageKind.system;
    final ask = message.kind == MessageKind.ask;
    final private = message.withId != null;
    final name = private
        ? _s.privately(_store.authorOf(message))
        : message.memberName;
    final reading = _alerts.inFront &&
        _tab == _chatTab &&
        _store.chatWith == message.withId;
    // A question waits for an answer, so it always comes through.
    final mustSee = ask || isWarning(message);
    if ((_settings.chatAlerts && !reading) || mustSee) {
      unawaited(
        _alerts.show(
          AlertKind.chat,
          system ? _s.appName : name,
          text,
        ),
      );
    }
    if (ask) {
      unawaited(_reply(message));
    } else if (!reading &&
        _alerts.inFront &&
        (_settings.chatAlerts || mustSee)) {
      _show(
        system ? text : '$name: $text',
        action: SnackBarAction(
          label: _s.chat,
          onPressed: () => openChat(message.withId),
        ),
      );
    }
  }

  Future<void> _reply(FamilyMessage ask) async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    final reply = await showReplySheet(context, ask.memberName);
    _sheetOpen = false;
    if (reply != null) await _send(reply);
  }

  Future<void> _onEvent(FamilyEvent event) async {
    if (!mounted || !_settings.placeAlerts) return;
    final text = _s.event(event);
    unawaited(_alerts.show(AlertKind.place, text, _s.appName));
    if (!_alerts.inFront) return;
    if (event.type == EventType.left || _sheetOpen || _sosOpen || _callOpen) {
      _show(text);
      return;
    }
    _sheetOpen = true;
    final greet = await showArrivalSheet(
      context,
      event,
      member: _store.memberById(event.memberId),
    );
    _sheetOpen = false;
    if (greet ?? false) await _send('#safe');
  }

  Future<void> _send(String text) async {
    if (!mounted) return;
    final sent = await runOrExplain(
      context,
      () => _store.repository.sendReply(text),
    );
    if (sent) _show(_s.answerSent);
  }

  void _show(String text, {SnackBarAction? action}) {
    if (!mounted || _callOpen || _sosOpen) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: action,
          // Goes away by itself, also with a button on it.
          persist: false,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final unread = StoreScope.of(context).allUnread;
    final missed =
        CallScope.of(context).missedSince(AppScope.of(context).callsSeen);
    final wide = isWide(context);
    final tabs = <TabInfo>[
      (
        icon: Icons.map_outlined,
        selectedIcon: Icons.map_rounded,
        label: s.map,
        badge: 0,
      ),
      (
        icon: Icons.forum_outlined,
        selectedIcon: Icons.forum_rounded,
        label: s.chat,
        badge: unread + missed,
      ),
      (
        icon: Icons.home_work_outlined,
        selectedIcon: Icons.home_work_rounded,
        label: s.places,
        badge: 0,
      ),
      (
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: s.account,
        badge: 0,
      ),
    ];
    // The places lie over the map, which is never left. Where there is room
    // for a page next to it they are a page.
    final pages = LayoutBuilder(
      key: _pagesKey,
      builder: (context, box) {
        final overMap = !wide && _tab == 2;
        final map = MapScreen(
          key: _mapKey,
          covered: overMap ? box.maxHeight * PlacesSheet.start : null,
          onExpand: (on) => setState(() => _fullMap = on),
        );
        final chat = ChatScreen(onShowOnMap: _showOnMap);
        return TabFade(
          tab: overMap ? 0 : _tab,
          child: IndexedStack(
            index: overMap ? 0 : _tab,
            children: [
              Stack(
                fit: StackFit.expand,
                children: [
                  map,
                  if (overMap)
                    Appear(
                      from: const Offset(0, 80),
                      child: PlacesSheet(showsHistory: _history),
                    ),
                ],
              ),
              chat,
              if (wide)
                PlacesScreen(showsHistory: _history)
              else
                const SizedBox.shrink(),
              const AccountScreen(),
            ],
          ),
        );
      },
    );
    // The back button returns to the map before it leaves the app.
    return PopScope(
      canPop: _tab == 0 && !_fullMap,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_fullMap) {
          _mapKey.currentState?.expand(false);
        } else if (_tab == _chatTab && _store.chatWith != null) {
          _store.chatWith = null;
        } else {
          _open(0);
        }
      },
      child: Scaffold(
      body: Row(
        children: [
          if (wide && !_fullMap) SideBar(tabs: tabs, picked: _tab, onPick: _open),
          Expanded(
            child: Column(
              children: [
                Expanded(child: pages),
                if (_callSmall) CallBar(onOpen: _openCall),
                UpdateBar(updates: _updates),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide || _fullMap
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _open,
              destinations: [
                for (final tab in tabs)
                  NavigationDestination(
                    icon: Badge.count(
                      count: tab.badge,
                      isLabelVisible: tab.badge > 0,
                      child: Icon(tab.icon),
                    ),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: tab.label,
                  ),
              ],
            ),
      ),
    );
  }
}
