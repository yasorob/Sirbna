@Tags(['screens'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/brand/splash.dart';
import 'package:sirbna/data/app_settings.dart';
import 'package:sirbna/data/call_controller.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/data/place_search.dart';
import 'package:sirbna/l10n/strings.dart';
import 'package:sirbna/data/plans.dart';
import 'package:sirbna/screens/widgets_screen.dart';
import 'package:sirbna/screens/rights_screen.dart';
import 'package:sirbna/screens/route_screen.dart';
import 'package:sirbna/screens/plan_sheets.dart';
import 'package:sirbna/screens/chat_media.dart';
import 'package:sirbna/screens/calls_screen.dart';
import 'package:sirbna/screens/checks_screen.dart';
import 'package:sirbna/screens/always_on_screen.dart';
import 'package:sirbna/screens/family_screen.dart';
import 'package:sirbna/screens/help_screen.dart';
import 'package:sirbna/screens/invite_screen.dart';
import 'package:sirbna/screens/more_sheet.dart';
import 'package:sirbna/screens/settings_screens.dart';
import 'package:sirbna/screens/member_sheet.dart';
import 'package:sirbna/screens/place_editor.dart';
import 'package:sirbna/screens/profile_screen.dart';
import 'package:sirbna/screens/return_code_screen.dart';
import 'package:sirbna/screens/shell_screen.dart';
import 'package:sirbna/screens/sos_screen.dart';
import 'package:sirbna/screens/sounds_screen.dart';
import 'package:sirbna/widgets/base_map.dart';
import 'package:sirbna/widgets/photo_picker.dart';
import 'package:sirbna/widgets/run_or_explain.dart';
import 'package:sirbna/screens/account_screen.dart';
import 'package:sirbna/screens/ask_sheet.dart';
import 'package:sirbna/screens/reply_sheet.dart';
import 'package:sirbna/data/call_engine.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/voice.dart';
import 'package:sirbna/widgets/side_bar.dart';

import 'fakes.dart';

/// flutter test --tags screens --update-goldens
void main() {
  setUpAll(() async {
    BrandTiles.hidden = true;
    Future<ByteData> read(File file) async =>
        ByteData.sublistView(await file.readAsBytes());
    for (final (family, script) in [
      ('Alexandria', 'arabic'),
      ('AlexandriaLatin', 'latin'),
    ]) {
      final loader = FontLoader(family);
      for (final weight in [400, 600, 700]) {
        loader.addFont(
          read(File('assets/fonts/Alexandria-$script-$weight.ttf')),
        );
      }
      await loader.load();
    }
    final root = Platform.environment['FLUTTER_ROOT'];
    final icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(read(icons))).load();
    }
  });

  for (final (look, english, theme, size, textScale) in [
    ('ar', false, ThemeMode.light, const Size(780, 1688), 1.0),
    ('en-night', true, ThemeMode.dark, const Size(780, 1688), 1.0),
    // As many have it: a smaller phone, with letters a little larger.
    ('ar-mid', false, ThemeMode.light, const Size(720, 1600), 1.2),
    ('ar-side', false, ThemeMode.light, const Size(1688, 740), 1.0),
    // An older phone with the text made large.
    ('ar-large', false, ThemeMode.light, const Size(720, 1280), 1.4),
  ]) {
    testWidgets('screens $look', (tester) async {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final s = S(english);
      final repository = FakeRepository();
      final settings = AppSettings()
        ..routeTold = true
        ..language = english ? 'en' : 'ar'
        ..themeMode = theme;
      final store = FamilyStore(
        repository: repository,
        location: FakeLocation(),
        seenAlerts: MemorySeenAlerts(),
      );
      final engine = FakeEngine();
      final calls =
          CallController(repository: repository, newEngine: () => engine);
      final now = DateTime.now();
      final photos = [
        drawnPhoto(),
        drawnPhoto(back: [150, 205, 235]),
      ];
      var shot = 0;

      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      Future<void> shoot(String name) async {
        await settle();
        shot++;
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens/$look/${'$shot'.padLeft(2, '0')}-$name.png',
          ),
        );
      }

      await store.load();
      await tester.pumpWidget(
        SirbnaApp(
          store: store,
          settings: settings,
          calls: calls,
          alerts: FakeAlerts(),
          watch: FakeWatch(),
        ),
      );
      final page = tester.element(find.byType(MaterialApp));
      await tester.runAsync(() async {
        for (final photo in photos) {
          await precacheImage(MemoryImage(photo), page);
        }
      });
      await shoot('intro');
      settings.seenIntro = true;
      await shoot('welcome');
      await tester.ensureVisible(find.text(s.comingBack));
      await tester.tap(find.text(s.comingBack));
      await shoot('come-back');

      final names = english
          ? ('Noura', 'Dad', 'Sara', 'The Khalids')
          : ('نورة', 'أبوي', 'سارة', 'عائلة أبو خالد');
      await repository.createFamily(names.$4, names.$1);
      await store.load();
      await settle();
      repository.places.add([
        Place(
          id: 'h',
          name: s.placeIdeas[0].$2,
          center: const LatLng(24.7743, 46.6386),
          icon: 'home',
        ),
        Place(
          id: 's',
          name: s.placeIdeas[1].$2,
          center: const LatLng(24.7812, 46.6502),
          icon: 'school',
          color: 4,
          alertOn: AlertOn.arrived,
        ),
        Place(
          id: 'g',
          name: s.placeIdeas[3].$2,
          center: const LatLng(24.7612, 46.6602),
          icon: 'grandma',
          color: 5,
          alerts: false,
        ),
      ]);
      repository.members.add([
        Member(
          id: 'me',
          name: names.$1,
          isMe: true,
          isAdmin: true,
          position: const LatLng(24.7743, 46.6386),
          updatedAt: now,
          battery: 76,
          photo: photos[0],
          color: 5,
          lastRead: 11,
        ),
        Member(
          id: 'dad',
          name: names.$2,
          position: const LatLng(24.77434, 46.63862),
          updatedAt: now,
          battery: 62,
          sharesRoute: true,
          phone: '0500000000',
          lastRead: 11,
        ),
        Member(
          id: 'sara',
          name: names.$3,
          position: const LatLng(24.7812, 46.6502),
          updatedAt: now.subtract(const Duration(minutes: 4)),
          battery: 14,
          photo: photos[1],
          color: 2,
        ),
      ]);
      FamilyMessage line(
        int id,
        String who,
        String name,
        MessageKind kind,
        String? text, {
        int? replyTo,
        LatLng? at,
        String? extra,
      }) =>
          FamilyMessage(
            id: id,
            kind: kind,
            memberId: who,
            memberName: name,
            at: now.subtract(Duration(minutes: 60 - id * 4)),
            isMine: who == 'me',
            text: text,
            replyTo: replyTo,
            position: at,
            extra: extra,
          );
      FamilyMessage media(int id, String who, String name, MediaKind kind) =>
          FamilyMessage(
            id: id,
            kind: MessageKind.text,
            memberId: who,
            memberName: name,
            at: now.subtract(Duration(minutes: 60 - id * 4)),
            isMine: who == 'me',
            text: '🎤',
            media: kind,
            seconds: 14,
          );
      repository.chat.add([
        media(11, 'me', names.$1, MediaKind.voice),
        media(10, 'dad', names.$2, MediaKind.photo),
        line(9, 'me', names.$1, MessageKind.text,
            english ? 'See you at dinner!' : 'أشوفكم على العشاء!'),
        line(8, 'sara', names.$3, MessageKind.location, null,
            at: const LatLng(24.78, 46.65)),
        line(7, 'sara', names.$3, MessageKind.system, 'battery', extra: '14'),
        line(6, 'dad', names.$2, MessageKind.reply, '#road'),
        line(5, 'me', names.$1, MessageKind.ask, null),
        line(4, 'me', names.$1, MessageKind.text,
            english ? 'I will' : 'أنا أجيبه', replyTo: 3),
        line(
          3,
          'dad',
          names.$2,
          MessageKind.text,
          english
              ? 'Who can bring bread on the way home?'
              : 'من يجيب معه خبز وهو راجع للبيت؟',
        ),
        line(2, 'dad', names.$2, MessageKind.text,
            english ? 'Good evening' : 'مساء الخير'),
        line(1, 'sara', names.$3, MessageKind.system, 'joined'),
      ]);
      repository.reactions.add([
        const Reaction(messageId: 4, memberId: 'dad', emoji: '❤️'),
        const Reaction(messageId: 4, memberId: 'sara', emoji: '❤️'),
      ]);
      repository.events.add([
        for (final (i, (id, name, place, type, hours)) in [
          ('dad', names.$2, 0, EventType.arrived, 1),
          ('sara', names.$3, 1, EventType.arrived, 8),
          ('sara', names.$3, 0, EventType.left, 9),
          ('dad', names.$2, 0, EventType.left, 30),
        ].indexed)
          FamilyEvent(
            id: 10 - i,
            memberId: id,
            memberName: name,
            placeName: s.placeIdeas[place].$2,
            type: type,
            at: now.subtract(Duration(hours: hours)),
          ),
      ]);
      RoutePoint point(int from, int until, double lat, double lng, [int? v]) =>
          RoutePoint(
            from: DateTime(now.year, now.month, now.day, 7, from),
            until: DateTime(now.year, now.month, now.day, 7, until),
            position: LatLng(lat, lng),
            speed: v,
          );
      repository.route = DayRoute([
        point(0, 40, 24.7743, 46.6386),
        point(42, 42, 24.7760, 46.6440, 48),
        point(44, 44, 24.7790, 46.6480, 71),
        point(46, 75, 24.7812, 46.6502),
        point(78, 78, 24.7750, 46.6540, 64),
        point(81, 260, 24.7700, 46.6560),
      ]);
      repository.kept[10] = photos[1];
      repository.kept[11] = photos[0];
      await shoot('map');
      if (find.byIcon(Icons.keyboard_arrow_up_rounded).evaluate().isNotEmpty) {
        await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
        await shoot('map-details');
        await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
        await settle();
      }
      PlaceSearch.shared = FakePhoton().search;
      await tester.tap(find.text(s.searchMap));
      await shoot('search');
      final shellNow = tester.state<ShellScreenState>(
        find.byType(ShellScreen, skipOffstage: false),
      );
      Navigator.of(shellNow.context).pop();
      await settle();
      shellNow.showMember('sara');
      await shoot('near-sara');
      shellNow.showNear('sara', Nearby.pharmacy);
      await shoot('nearby');
      await tester.tap(find.text('Lemon Pharmacy'));
      await shoot('spot');
      await tester.tap(find.byTooltip(s.close));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip(s.close));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip(s.expandMap));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip(s.showEveryone));
      await shoot('full-map');
      await tester.tap(find.byTooltip(s.shrinkMap));
      await tester.pump(const Duration(milliseconds: 400));
      const park = LatLng(24.7700, 46.6560);
      final parkName = english ? 'Family park' : 'حديقة الحي';
      repository.plans.add(
        Plans(
          trips: [
            Trip(
              memberId: 'sara',
              name: s.placeIdeas[0].$2,
              to: const LatLng(24.7743, 46.6386),
              radius: 150,
              startedAt: now,
              from: const LatLng(24.7812, 46.6502),
            ),
          ],
          meetup: Meetup(
            name: parkName,
            position: park,
            at: DateTime(now.year, now.month, now.day, 23, 30),
            madeBy: 'dad',
            answers: const {'dad': true, 'sara': false},
          ),
          checks: const [
            ArrivalCheck(
              id: 'c',
              memberId: 'sara',
              placeId: 's',
              hour: 7,
              minute: 30,
              days: {7, 1, 2, 3, 4},
            ),
          ],
        ),
      );
      await settle();
      if (find.byTooltip(s.showEveryone).evaluate().isEmpty) {
        await tester.tap(find.byTooltip(s.showMe));
        await settle();
      }
      await tester.tap(find.byTooltip(s.showEveryone));
      await shoot('plans');
      for (final (tab, name) in [
        (s.chat, 'chat'),
        (s.places, 'places'),
        (s.history, 'history'),
        (s.account, 'account'),
      ]) {
        await tester.tap(
          name == 'history'
              ? find.text(tab)
              : find.descendant(
                  of: find.byType(
                    size.width > size.height ? SideBar : NavigationBar,
                  ),
                  matching: find.text(tab),
                ),
        );
        await shoot(name);
        if (name != 'chat') continue;
        FamilyMessage private(int id, String who, String? text,
                {MediaKind? media, bool isSeen = true}) =>
            FamilyMessage(
              id: id,
              kind: MessageKind.text,
              memberId: who,
              memberName: '',
              at: now.subtract(Duration(minutes: 60 - id)),
              isMine: who == 'me',
              text: text,
              withId: 'dad',
              media: media,
              isSeen: isSeen,
              emojis: id == 30 ? const {'dad': '❤️'} : const {},
            );
        repository.kept[31] = photos[1];
        repository.direct.add([
          private(33, 'dad', english ? 'Don’t tell her!' : 'لا تقولين لها!',
              isSeen: false),
        ]);
        await shoot('chat-unread');
        final tabs = tester.state<ShellScreenState>(find.byType(ShellScreen));
        tabs.openChat('dad');
        repository.direct.add([
          private(32, 'me', english ? 'She will love it' : 'بتفرح فيها مرة'),
          private(31, 'dad', '📷', media: MediaKind.photo),
          private(30, 'me',
              english ? 'What about Sara’s gift?' : 'وش صار على هدية سارة؟'),
        ]);
        await shoot('private');
        showPhoto(tabs.context, photos[1]).ignore();
        await shoot('photo');
        Navigator.of(tabs.context, rootNavigator: true).pop();
        await settle();
        tabs.openChat(null);
        repository.direct.add([]);
        await settle();
      }

      final shell = tester.element(find.byType(ShellScreen));
      showMeetup(shell).ignore();
      await shoot('meetup');
      Navigator.of(shell).pop();
      await settle();
      goThere(shell).ignore();
      await shoot('where-to');
      Navigator.of(shell).pop();
      await settle();
      showMemberSheet(shell, 'sara').ignore();
      await shoot('person');
      Navigator.of(shell).pop();
      await settle();

      for (final (name, screen) in [
        ('late', const ChecksScreen()),
        ('route-off', const RouteScreen(memberId: 'me')),
        ('route', const RouteScreen(memberId: 'dad')),
        ('widgets', const WidgetsScreen()),
        ('family', const FamilyScreen()),
        ('profile', const ProfileScreen()),
        ('place', PlaceEditor(place: store.places[1])),
        (
          'place-shared',
          PlaceEditor(
            place: Place(
              id: '',
              name: english ? "Uncle's" : 'بيت عمي',
              center: const LatLng(24.7812, 46.6502),
            ),
            note: s.spotAbout,
          ),
        ),
        ('alerts', const AlertsScreen()),
        ('look', const LookScreen()),
        ('sounds', const SoundsScreen()),
        ('always-on', const AlwaysOnScreen()),
        ('return-code', const ReturnCodeScreen()),
        ('invite', const InviteScreen()),
        ('help', const HelpScreen()),
        ('sos', const SosScreen()),
      ]) {
        Navigator.of(shell)
            .push(MaterialPageRoute<void>(builder: (_) => screen))
            .ignore();
        await shoot(name);
        Navigator.of(shell).pop();
        await settle();
      }

      calls.call('dad').ignore();
      await shoot('call');
      // Not awaited: closing a stream never completes in a widget test.
      calls.hangUp().ignore();
      await settle();
      await tester.tap(find.text(s.ok));
      await settle();

      repository.events.add([
        FamilyEvent(
          id: 99,
          memberId: 'sara',
          memberName: names.$3,
          placeName: s.placeIdeas[0].$2,
          type: EventType.arrived,
          at: now,
        ),
        ...store.events,
      ]);
      await shoot('arrival');
      await tester.tap(find.text(s.ok));
      await settle();

      // What only shows for a moment, or in a state of its own.
      final top = Navigator.of(shell, rootNavigator: true);
      Future<void> over(String name, Future<Object?> page) async {
        page.ignore();
        await shoot(name);
        top.pop();
        await settle();
      }

      Future<void> go(String tab) async {
        await tester.tap(
          find.descendant(
            of: find.byType(
              size.width > size.height ? SideBar : NavigationBar,
            ),
            matching: find.text(tab),
          ),
        );
        await settle();
      }

      final lines = store.chat;
      await store.ask();
      repository.chat.add([
        line(12, 'dad', names.$2, MessageKind.reply, '#road'),
        ...lines,
      ]);
      await over('more', showMoreSheet(shell));
      await over('ask', showAskSheet(shell));
      await over('reply', showReplySheet(shell, names.$2));
      await over('people', showPeopleSheet(shell, store.members));
      await over('me', showMemberSheet(shell, 'me'));
      await over('meet-where', planMeetup(shell));
      final image = (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(photos[1]);
        return (await codec.getNextFrame()).image;
      }))!;
      await over(
        'frame-photo',
        top.push(
          MaterialPageRoute<Object>(builder: (_) => PhotoFrameScreen(image: image)),
        ),
      );
      await over(
        'sure',
        askFirst(
          shell,
          title: s.removeQuestion(names.$3),
          note: s.removeNote,
          yes: s.removeFromFamily,
        ),
      );
      runOrExplain(
        shell,
        () async => throw const FamilyException(FamilyError.adminOnly),
      ).ignore();
      await shoot('error');
      ScaffoldMessenger.of(shell).clearSnackBars();

      planMeetup(shell).ignore();
      await settle();
      await tester.tap(find.text(s.placeIdeas[0].$2).last);
      await shoot('meet-when');
      top.pop();
      await settle();

      top.push(MaterialPageRoute<void>(builder: (_) => const ChecksScreen())).ignore();
      await settle();
      await tester.tap(find.text(s.addCheck));
      await shoot('late-new');
      top.pop();
      await settle();
      top.pop();
      await settle();

      await go(s.chat);
      await tester.tap(find.byTooltip(s.attach));
      await shoot('attach');
      top.pop();
      await settle();
      // In the chat, before the ready answers below it.
      await tester.longPress(find.text(s.quick('#road')).first);
      await shoot('message-actions');
      await tester.tap(find.text(s.answer));
      await shoot('answering');
      VoiceRecorder.create = FakeRecorder.new;
      await tester.tap(find.byTooltip(s.recordVoice));
      await shoot('recording');
      await tester.tap(find.byTooltip(s.cancel).last);
      await settle();
      repository.error = FamilyError.offline;
      store.sendMessage(english ? 'On my way!' : 'جاي بالطريق!').ignore();
      await shoot('not-sent');
      repository.error = null;
      store.discard(store.outgoing.single);
      tester.state<ShellScreenState>(find.byType(ShellScreen)).openChat('sara');
      await shoot('private-empty');

      await go(s.account);
      await tester.drag(
        find
            .descendant(
              of: find.byType(AccountScreen),
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(0, -4000),
      );
      await shoot('account-end');

      FamilyMessage sos(String who, String name) => FamilyMessage(
            id: 50,
            kind: MessageKind.sos,
            memberId: who,
            memberName: name,
            at: now,
            isMine: who == 'me',
            position: const LatLng(24.7812, 46.6502),
          );
      repository.sosCalls.add([sos('dad', names.$2)]);
      await shoot('sos-alert');
      repository.sosCalls.add([]);
      await shoot('sos-over');
      top.pop();
      await settle();
      repository.sosCalls.add([sos('me', names.$1)]);
      await go(s.map);
      await shoot('my-sos-map');
      await over(
        'my-sos',
        top.push(MaterialPageRoute<Object>(builder: (_) => const SosScreen())),
      );
      repository.sosCalls.add([]);

      repository.calls.add([
        CallInfo(
          id: 'c',
          callerId: 'dad',
          calleeId: 'me',
          status: CallStatus.ringing,
          at: DateTime.now(),
          isIncoming: true,
          offer: 'offer',
        ),
      ]);
      await shoot('incoming');
      calls.accept().ignore();
      await settle();
      engine.emit(EngineState.connected);
      await shoot('talking');
      await tester.tap(find.byTooltip(s.shrinkCall));
      await settle();
      await shoot('call-behind');
      await tester.tap(find.text(s.inCallWith(names.$2)));
      await settle();
      calls.hangUp().ignore();
      await shoot('call-over');
      await tester.tap(find.text(s.ok));
      await settle();

      CallInfo past(String id, String from, CallStatus status, int hours, [int? s]) {
        final at = DateTime.now().subtract(Duration(hours: hours));
        return CallInfo(
          id: id,
          callerId: from,
          calleeId: from == 'me' ? 'dad' : 'me',
          status: status,
          at: at,
          isIncoming: from != 'me',
          answeredAt: s == null ? null : at,
          endedAt: s == null ? null : at.add(Duration(seconds: s)),
        );
      }

      repository.calls.add([
        past('1', 'dad', CallStatus.missed, 1),
        past('2', 'me', CallStatus.ended, 3, 194),
        past('3', 'me', CallStatus.missed, 5),
        past('4', 'dad', CallStatus.ended, 26, 42),
        past('5', 'dad', CallStatus.declined, 30),
      ]);
      await over(
        'rights',
        top.push(
          MaterialPageRoute<Object>(
            builder: (_) => const RightsScreen(memberId: 'sara'),
          ),
        ),
      );
      await over(
        'calls',
        top.push(MaterialPageRoute<Object>(builder: (_) => const CallsScreen())),
      );

      final all = store.members;
      repository.members.add([
        all[0].withPause(now.add(const Duration(hours: 1))),
        all[1],
        all[2],
      ]);
      await shoot('paused');
      await go(s.account);
      await shoot('paused-account');
      repository
        ..members.add([all[0]])
        ..chat.add([])
        ..events.add([])
        ..places.add([])
        ..plans.add(const Plans());
      for (final (tab, name) in [
        (s.map, 'alone'),
        (s.chat, 'alone-chat'),
        (s.places, 'alone-places'),
        (s.history, 'alone-history'),
      ]) {
        if (name == 'alone-places') {
          tester
              .state<ShellScreenState>(find.byType(ShellScreen))
              .openPlaces();
        } else if (name == 'alone-history') {
          await tester.tap(find.text(tab));
        } else {
          await go(tab);
        }
        await shoot(name);
      }
      repository.error = FamilyError.offline;
      unawaited(store.load());
      await shoot('offline');

      await tester.pumpWidget(const SizedBox());
      store.dispose();
      calls.dispose();
      await tester.pump(const Duration(minutes: 1));
    });
  }

  testWidgets('opening', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    for (final percent in [0, 14, 26, 50, 62, 85]) {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'Alexandria'),
            child: SplashFrame(progress: percent / 100),
          ),
        ),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('screens/opening/$percent.png'),
      );
    }
  });
}
