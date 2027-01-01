import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/brand/looks.dart';
import 'package:sirbna/data/alert_sounds.dart';
import 'package:sirbna/data/map_link.dart';
import 'package:sirbna/screens/place_editor.dart';
import 'package:sirbna/screens/sounds_screen.dart';
import 'package:sirbna/data/alert_player.dart';
import 'package:sirbna/data/app_settings.dart';
import 'package:sirbna/data/call_controller.dart';
import 'package:sirbna/data/call_engine.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/location_service.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/data/place_search.dart';
import 'package:sirbna/data/plans.dart';
import 'package:sirbna/data/voice.dart';
import 'package:sirbna/screens/chat_media.dart';
import 'package:sirbna/l10n/strings.dart';
import 'package:sirbna/screens/search_screen.dart';
import 'package:sirbna/screens/map_cards.dart';
import 'package:sirbna/screens/account_screen.dart';
import 'package:sirbna/screens/call_screen.dart';
import 'package:sirbna/screens/intro_screen.dart';
import 'package:sirbna/screens/invite_screen.dart';
import 'package:sirbna/screens/settings_screens.dart';
import 'package:sirbna/screens/shell_screen.dart';
import 'package:sirbna/screens/sos_alert_screen.dart';
import 'package:sirbna/screens/welcome_screen.dart';
import 'package:sirbna/widgets/base_map.dart';
import 'package:sirbna/widgets/member_pin.dart';
import 'package:sirbna/widgets/photo_picker.dart';
import 'package:sirbna/widgets/side_bar.dart';

import 'fakes.dart';

void main() {
  const s = S(false);
  late FakeRepository repository;
  late FamilyStore store;
  late FakeLocation location;
  late AppSettings settings;
  late FakeAlerts alerts;
  late FakeEngine engine;
  late CallController calls;

  setUp(() {
    BrandTiles.hidden = true;
    repository = FakeRepository();
    store = FamilyStore(
      repository: repository,
      location: location = FakeLocation(),
      seenAlerts: MemorySeenAlerts(),
    );
    settings = AppSettings()
      ..language = 'ar'
      ..seenIntro = true
      ..routeTold = true;
    alerts = FakeAlerts();
    engine = FakeEngine();
    calls = CallController(repository: repository, newEngine: () => engine);
  });

  Member person(
    String id, {
    bool isMe = false,
    bool isAdmin = false,
    LatLng? at,
    String? phone,
  }) =>
      Member(
        id: id,
        name: id,
        position: at,
        updatedAt: at == null ? null : DateTime.now(),
        isMe: isMe,
        isAdmin: isAdmin,
        phone: phone,
      );

  FamilyMessage message(
    MessageKind kind, {
    int id = 1,
    String? text,
    bool isMine = false,
  }) =>
      FamilyMessage(
        id: id,
        kind: kind,
        memberId: isMine ? 'نورة' : 'سارة',
        memberName: isMine ? 'نورة' : 'سارة',
        at: DateTime.now(),
        text: text,
        isMine: isMine,
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Opens the app at a phone's size.
  Future<void> open(
    WidgetTester tester, {
    bool inFamily = true,
    FakeWatch? watch,
  }) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    if (inFamily) await repository.createFamily('عائلتنا', 'نورة');
    await store.load();
    await tester.pumpWidget(
      SirbnaApp(
        store: store,
        settings: settings,
        calls: calls,
        alerts: alerts,
        watch: watch,
      ),
    );
    await settle(tester);
  }

  Future<void> addFamily(WidgetTester tester, {bool admin = false}) async {
    repository.members.add([
      person('نورة', isMe: true, isAdmin: admin),
      person('سارة', phone: '0500000000'),
    ]);
    repository.chat.add([]);
    await settle(tester);
  }

  Future<void> scrollTo(WidgetTester tester, Finder what) async {
    await tester.scrollUntilVisible(
      what,
      150,
      scrollable: find
          .descendant(
            of: find.byType(AccountScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(tester);
  }

  /// Stops the timers before the test ends.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    calls.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('the first time starts with an introduction', (tester) async {
    settings.seenIntro = false;
    await open(tester, inFamily: false);
    expect(find.byType(IntroScreen), findsOneWidget);
    await tester.tap(find.text(s.next));
    await settle(tester);
    await tester.tap(find.text(s.next));
    await settle(tester);
    await tester.tap(find.text(s.start));
    await settle(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('a new family needs both names, then opens', (tester) async {
    await open(tester, inFamily: false);
    await tester.ensureVisible(find.text(s.startFlock));
    await tester.tap(find.text(s.startFlock));
    await tester.pump();
    expect(find.text(s.needNames), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'نورة');
    await tester.enterText(find.byType(TextField).last, 'عائلتنا');
    await tester.ensureVisible(find.text(s.startFlock));
    await tester.tap(find.text(s.startFlock));
    await settle(tester);
    expect(find.byType(ShellScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('a wrong invite code is explained', (tester) async {
    await open(tester, inFamily: false);
    await tester.tap(find.text(s.haveInvite));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'سارة');
    await tester.enterText(find.byType(TextField).last, 'NOPE');
    repository.error = FamilyError.badCode;
    await tester.ensureVisible(find.text(s.joinFlock));
    await tester.tap(find.text(s.joinFlock));
    await tester.pump();
    await tester.pump();
    expect(find.text(s.error(FamilyError.badCode)), findsOneWidget);
    await close(tester);
  });

  testWidgets('a return code is all it takes to come back', (tester) async {
    await open(tester, inFamily: false);
    await tester.tap(find.text(s.comingBack));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1234 abcd 5678 ef90');
    await tester.ensureVisible(find.text(s.returnToFlock));
    await tester.tap(find.text(s.returnToFlock));
    await settle(tester);
    expect(repository.rejoinedWith, '1234ABCD5678EF90');
    expect(find.byType(ShellScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('a phone that is out goes back to the start', (tester) async {
    await open(tester);
    repository.members.add([person('نورة', isMe: true)]);
    await settle(tester);
    await tester.tap(find.text(s.inviteFamily));
    await settle(tester);
    repository.family = null;
    repository.members.add([]);
    await settle(tester);
    expect(find.byType(InviteScreen), findsNothing);
    expect(find.text(s.movedAway), findsOneWidget);
    await close(tester);
  });

  testWidgets('someone alone is offered the invite code', (tester) async {
    await open(tester);
    repository.members.add([person('نورة', isMe: true)]);
    await settle(tester);
    await tester.tap(find.text(s.inviteFamily));
    await settle(tester);
    expect(find.byType(InviteScreen), findsOneWidget);
    expect(find.text('AB12 CD34 EF'), findsOneWidget);
    await close(tester);
  });

  testWidgets('people next to each other share one pin', (tester) async {
    await open(tester);
    const home = LatLng(24.7743, 46.6386);
    repository.members.add([
      person('نورة', isMe: true, at: home),
      // About five meters away.
      person('أبوي', at: const LatLng(24.77434, 46.63862)),
      person('سارة', at: const LatLng(24.7812, 46.6502)),
      person('خالد'),
    ]);
    await settle(tester);
    expect(find.byType(MemberPin), findsNWidgets(2));
    expect(find.text('أنا وأبوي'), findsOneWidget);
    expect(find.textContaining('جنبك'), findsOneWidget);
    await close(tester);
  });

  testWidgets('asking shows each reply as it comes', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.whereAreYou));
    await settle(tester);
    expect(find.text(s.waiting), findsOneWidget);
    repository.chat.add([message(MessageKind.reply, text: '#work')]);
    await settle(tester);
    expect(find.text(s.waiting), findsNothing);
    expect(find.text('بالدوام'), findsWidgets);
    await close(tester);
  });

  testWidgets('answers a question from the family', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.chat.add([message(MessageKind.ask)]);
    await settle(tester);
    await tester.tap(find.text('بالبيت'));
    await settle(tester);
    expect(repository.replies, ['#home']);
    await close(tester);
  });

  testWidgets('writes and reacts in the chat', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    expect(find.text(s.chatEmpty), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'السلام عليكم');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    expect(repository.written, ['السلام عليكم']);

    repository.chat.add([message(MessageKind.text, id: 5, text: 'وعليكم السلام')]);
    await settle(tester);
    expect(repository.read, [5]);
    await tester.longPress(find.text('وعليكم السلام'));
    await settle(tester);
    await tester.tap(find.text('❤️'));
    await settle(tester);
    expect(repository.reacted, [(5, '❤️')]);
    await close(tester);
  });

  testWidgets('a message shows a badge until the chat opens', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.chat.add([message(MessageKind.text, id: 5, text: 'وينك؟')]);
    await settle(tester);
    expect(find.text('سارة: وينك؟'), findsOneWidget);
    expect(alerts.shown.single.$1, AlertKind.chat);
    expect(find.widgetWithText(Badge, '1'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an arrival can be greeted', (tester) async {
    await open(tester);
    repository.events.add([]);
    await settle(tester);
    repository.events.add([
      FamilyEvent(
        id: 1,
        memberId: 'سارة',
        memberName: 'سارة',
        placeName: 'البيت',
        type: EventType.arrived,
        at: DateTime.now(),
      ),
    ]);
    await settle(tester);
    await tester.tap(find.text('الحمد لله على السلامة'));
    await settle(tester);
    expect(repository.replies, ['#safe']);
    await close(tester);
  });

  testWidgets('a closed call for help does not come back', (tester) async {
    await open(tester);
    final call = message(MessageKind.sos);
    repository.sosCalls.add([call]);
    await settle(tester);
    expect(find.text(s.sosFrom('سارة')), findsOneWidget);
    expect(alerts.shown.single.$1, AlertKind.sos);
    await tester.tap(find.text(s.sosSeen));
    await settle(tester);
    repository.sosCalls.add([call]);
    await settle(tester);
    expect(find.byType(SosAlertScreen), findsNothing);
    await close(tester);
  });

  testWidgets('a cancelled call for help turns calm', (tester) async {
    await open(tester);
    repository.sosCalls.add([message(MessageKind.sos)]);
    await settle(tester);
    repository.sosCalls.add([]);
    await settle(tester);
    expect(find.text(s.sosFrom('سارة')), findsNothing);
    expect(find.text(s.sosOver('سارة')), findsOneWidget);
    await close(tester);
  });

  testWidgets('the emergency button needs a three second hold', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.byIcon(Icons.campaign_rounded));
    await settle(tester);
    final button = tester.getCenter(find.byIcon(Icons.campaign_rounded));
    final short = await tester.startGesture(button);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 1));
    await short.up();
    await tester.pump(const Duration(seconds: 2));
    expect(repository.sos, isEmpty);

    final long = await tester.startGesture(button);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 3100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.sos, hasLength(1));
    await long.up();

    repository.sosCalls.add([message(MessageKind.sos, isMine: true)]);
    await settle(tester);
    expect(find.text(s.sosCancel), findsOneWidget);
    await close(tester);
  });

  testWidgets('a hand that shakes still calls for help', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.byIcon(Icons.campaign_rounded));
    await settle(tester);
    final finger = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.campaign_rounded)));
    for (var i = 0; i < 32; i++) {
      await finger.moveBy(Offset(i.isEven ? 30 : -30, i.isEven ? 45 : -40));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.sos, hasLength(1));
    await finger.up();
    await settle(tester);
    await close(tester);
  });

  CallInfo call(
    String id,
    CallStatus status, {
    bool isIncoming = true,
    int minutesAgo = 5,
    int? seconds,
  }) {
    final at = DateTime.now().subtract(Duration(minutes: minutesAgo));
    return CallInfo(
      id: id,
      callerId: isIncoming ? 'سارة' : 'نورة',
      calleeId: isIncoming ? 'نورة' : 'سارة',
      status: status,
      at: at,
      isIncoming: isIncoming,
      offer: 'offer',
      answeredAt: seconds == null ? null : at,
      endedAt: seconds == null ? null : at.add(Duration(seconds: seconds)),
    );
  }

  testWidgets('a widget opens the chat, also with unread lines', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.chat.add([]);
    await settle(tester);
    repository.chat.add([message(MessageKind.text)]);
    await settle(tester);
    final shell = tester.state<ShellScreenState>(find.byType(ShellScreen));
    unawaited(shell.openTap(Uri.parse('sirbna://way')));
    await settle(tester);
    unawaited(shell.openTap(Uri.parse('sirbna://chat')));
    await settle(tester);
    await settle(tester);
    expect(find.text(s.chatNote), findsOneWidget);
    unawaited(shell.openTap(Uri.parse('sirbna://sos')));
    await settle(tester);
    expect(find.text(s.sosHold), findsOneWidget);
    await close(tester);
  });

  testWidgets('a call goes on while the app is used', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.calls.add([call('c', CallStatus.ringing, minutesAgo: 0)]);
    await settle(tester);
    // A ringing one can't be put aside.
    expect(find.byTooltip(s.shrinkCall), findsNothing);
    await tester.tap(find.byIcon(Icons.call_rounded));
    await settle(tester);
    engine.emit(EngineState.connected);
    await settle(tester);
    await tester.tap(find.byTooltip(s.shrinkCall));
    await settle(tester);
    expect(find.byType(CallScreen), findsNothing);
    expect(calls.phase, CallPhase.talking);
    expect(engine.disposed, isFalse);
    await tester.tap(find.text(s.inCallWith('سارة')));
    await settle(tester);
    expect(find.byType(CallScreen), findsOneWidget);
    await tester.tap(find.byTooltip(s.shrinkCall));
    await settle(tester);
    await tester.tap(find.byTooltip(s.hangUp));
    await settle(tester);
    expect(find.text(s.inCallWith('سارة')), findsNothing);
    expect(find.text(s.callEnded), findsOneWidget);
    expect(calls.phase, CallPhase.none);
    await close(tester);
  });

  testWidgets('the calls are listed, and the missed ones counted', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.calls.add([
      call('a', CallStatus.missed),
      call('b', CallStatus.ended, seconds: 75, minutesAgo: 60),
      call('c', CallStatus.missed, isIncoming: false, minutesAgo: 90),
      call('d', CallStatus.declined, isIncoming: false, minutesAgo: 95),
    ]);
    await settle(tester);
    final settings = AppScope.read(tester.element(find.byType(ShellScreen)));
    expect(calls.missedSince(settings.callsSeen), 1);
    await tester.tap(find.text(s.chat).last);
    await settle(tester);
    await tester.tap(find.byTooltip(s.callLog));
    await settle(tester);
    expect(find.textContaining('${s.callMissed} ·'), findsOneWidget);
    expect(find.textContaining('01:15'), findsOneWidget);
    expect(find.textContaining(s.callNoAnswerShort), findsOneWidget);
    expect(find.textContaining(s.callDeclinedShort), findsOneWidget);
    expect(calls.missedSince(settings.callsSeen), 0);
    await tester.tap(find.text(s.callsMissed));
    await settle(tester);
    expect(find.textContaining('01:15'), findsNothing);
    await close(tester);
  });

  testWidgets('a call rings, connects and ends', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.calls.add([
      CallInfo(
        id: 'c',
        callerId: 'سارة',
        calleeId: 'نورة',
        status: CallStatus.ringing,
        at: DateTime.now(),
        isIncoming: true,
        offer: 'offer',
      ),
    ]);
    await settle(tester);
    expect(find.byType(CallScreen), findsOneWidget);
    expect(alerts.ringing, isTrue);
    await tester.tap(find.byIcon(Icons.call_rounded));
    await settle(tester);
    expect(alerts.ringing, isFalse);
    engine.emit(EngineState.connected);
    await settle(tester);
    expect(find.textContaining('00:0'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await settle(tester);
    expect(find.text(s.callEnded), findsOneWidget);
    await tester.tap(find.text(s.ok));
    await settle(tester);
    expect(find.byType(CallScreen), findsNothing);
    expect(find.byType(ShellScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('only an admin sees how to remove someone', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text('سارة'));
    await settle(tester);
    await tester.ensureVisible(find.text(s.moreOptions));
    await tester.tap(find.text(s.moreOptions));
    await settle(tester);
    expect(find.text(s.makeReturnCode), findsOneWidget);
    expect(find.text(s.removeFromFamily), findsNothing);
    await addFamily(tester, admin: true);
    expect(find.text(s.removeFromFamily), findsOneWidget);
    await close(tester);
  });

  testWidgets('a place is saved with its icon and color', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.places));
    await settle(tester);
    await tester.ensureVisible(find.widgetWithText(ActionChip, 'المدرسة'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ActionChip, 'المدرسة'));
    await settle(tester);
    await tester.tap(find.text(s.savePlace));
    await settle(tester);
    expect(repository.saved.single.name, 'المدرسة');
    expect(repository.saved.single.icon, 'school');
    await close(tester);
  });

  testWidgets('language and night mode change right away', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.account));
    await settle(tester);
    await scrollTo(tester, find.text(s.lookPage));
    await tester.tap(find.text(s.lookPage));
    await settle(tester);
    await tester.tap(find.text(s.dark));
    await settle(tester);
    await tester.tap(find.text('English'));
    await settle(tester);
    expect(find.text('Appearance'), findsOneWidget);
    final context = tester.element(find.byType(LookScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(Directionality.of(context), TextDirection.ltr);
    await close(tester);
  });

  testWidgets('a photo takes the place of the icon', (tester) async {
    await open(tester);
    repository.members.add([
      Member(id: 'نورة', name: 'نورة', isMe: true, photo: drawnPhoto()),
    ]);
    await settle(tester);
    expect(find.byType(PersonPhoto), findsWidgets);
    await tester.tap(find.text(s.account));
    await settle(tester);
    await scrollTo(tester, find.text(s.profile));
    await tester.tap(find.text(s.profile));
    await settle(tester);
    expect(find.text(s.icon), findsNothing);
    await tester.tap(find.text(s.removePhoto));
    await settle(tester);
    expect(find.text(s.icon), findsOneWidget);
    await tester.tap(find.text(s.save));
    await settle(tester);
    expect(repository.photos, [null]);
    await close(tester);
  });

  testWidgets('framing a photo makes a small square one', (tester) async {
    Uint8List? made;
    final image = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(drawnPhoto());
      return (await codec.getNextFrame()).image;
    }))!;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => made = await Navigator.of(context).push(
              MaterialPageRoute<Uint8List>(
                builder: (_) => PhotoFrameScreen(image: image),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    // Turning the phone starts the frame over, and doesn't break it.
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    await settle(tester);
    await tester.tap(find.text(const S(true).usePhoto));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await settle(tester);
    final jpeg = img.decodeJpg(made!)!;
    expect((jpeg.width, jpeg.height), (320, 320));
    // The middle of the face is in the middle of the frame.
    expect(jpeg.getPixel(160, 170).r, greaterThan(190));
  });

  testWidgets('turning the phone keeps the page and what is written on it',
      (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'نص ما انرسل');
    tester.view.physicalSize = const Size(2200, 1080);
    await settle(tester);
    expect(find.byType(SideBar), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('نص ما انرسل'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a shared pin lists who is there', (tester) async {
    await open(tester);
    const home = LatLng(24.7, 46.6);
    repository.members.add([
      person('نورة', isMe: true, at: home),
      person('سارة', at: home),
    ]);
    await settle(tester);
    await tester.tap(find.text('2'));
    await settle(tester);
    expect(find.text(s.sameSpot), findsOneWidget);
    await close(tester);
  });

  testWidgets('the only admin hears what to do first', (tester) async {
    await open(tester);
    await addFamily(tester, admin: true);
    await tester.tap(find.text(s.account));
    await settle(tester);
    await scrollTo(tester, find.text(s.manageFamily));
    await tester.tap(find.text(s.manageFamily));
    await settle(tester);
    await tester.ensureVisible(find.text(s.adminCan));
    await tester.tap(find.text(s.adminCan));
    await settle(tester);
    expect(find.text(s.onlyAdmin), findsOneWidget);
    expect(find.text(s.stepDown), findsNothing);
    await tester.ensureVisible(find.text('سارة'));
    await tester.tap(find.text('سارة'));
    await settle(tester);
    await tester.ensureVisible(find.text(s.moreOptions));
    await tester.tap(find.text(s.moreOptions));
    await settle(tester);
    await tester.ensureVisible(find.text(s.roleAndRights));
    await tester.tap(find.text(s.roleAndRights));
    await settle(tester);
    await tester.tap(find.text(s.roleName(Role.child)));
    await settle(tester);
    await tester.tap(find.text(s.roleName(Role.admin)));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, s.makeAdmin));
    await settle(tester);
    expect(repository.roles, [('سارة', Role.child), ('سارة', Role.admin)]);
    await tester.tap(find.text(s.rightName(Right.places)));
    await settle(tester);
    expect(repository.rights, hasLength(1));
    expect(repository.rights.single.$2, isNot(contains(Right.places)));
    await close(tester);
  });

  testWidgets('a child sees everything, but changes nothing', (tester) async {
    await open(tester);
    repository.members.add([
      const Member(id: 'نورة', name: 'نورة', isMe: true, role: Role.child),
      person('سارة', isAdmin: true),
    ]);
    repository.places.add([
      const Place(id: 'p', name: 'المدرسة', center: LatLng(24.7, 46.6)),
    ]);
    await settle(tester);
    await tester.tap(find.text(s.places));
    await settle(tester);
    expect(find.text('المدرسة'), findsOneWidget);
    expect(find.text(s.addPlace), findsNothing);
    await tester.tap(find.text(s.account));
    await settle(tester);
    expect(find.text(s.inviteSomeone), findsNothing);
    await tester.ensureVisible(find.text(s.myRights));
    await tester.tap(find.text(s.myRights));
    await settle(tester);
    expect(find.text(s.roleName(Role.child)), findsOneWidget);
    expect(find.text(s.roleName(Role.admin)), findsNothing);
    await tester.tap(find.text(s.rightName(Right.places)));
    await settle(tester);
    expect(repository.rights, isEmpty);
    await close(tester);
  });

  testWidgets('the last one out can take the family back', (tester) async {
    await open(tester);
    repository.members.add([person('نورة', isMe: true, isAdmin: true)]);
    await settle(tester);
    await tester.tap(find.text(s.account));
    await settle(tester);
    await scrollTo(tester, find.text(s.leave));
    await tester.tap(find.text(s.leave));
    await settle(tester);
    await tester.tap(find.text(s.leaveAndKeep));
    await settle(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text(s.keptDays(7)), findsOneWidget);
    await tester.tap(find.text(s.takeItBack));
    await settle(tester);
    expect(repository.rejoinedWith, 'AAAABBBBCCCCDDDD');
    expect(settings.keptFamily, isNull);
    await close(tester);
  });

  testWidgets('the family sheet shows more when it is opened', (tester) async {
    await open(tester);
    repository.members.add([
      person('نورة', isMe: true),
      const Member(id: 'سارة', name: 'سارة', battery: 64),
    ]);
    await settle(tester);
    expect(find.text('64%'), findsNothing);
    expect(find.text(s.onMyWay), findsNothing);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
    await settle(tester);
    expect(find.text('64%'), findsOneWidget);
    await close(tester);
  });

  testWidgets('back returns to the map first', (tester) async {
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.places));
    await settle(tester);
    await tester.tap(find.text(s.history));
    await settle(tester);
    expect(find.text(s.historyEmpty), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text(s.whereAreYou), findsOneWidget);
    await close(tester);
  });

  testWidgets('a blocked location leads to the settings, and back', (
    tester,
  ) async {
    location.access = LocationAccess.blocked;
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.locationBlocked));
    await settle(tester);
    expect(location.opened, [LocationAccess.blocked]);
    location.access = LocationAccess.granted;
    await store.recheckLocation();
    await settle(tester);
    expect(find.text(s.locationBlocked), findsNothing);
    await close(tester);
  });

  testWidgets('a lost GPS signal comes back by itself', (tester) async {
    await open(tester);
    await addFamily(tester);
    location
      ..emit(const LatLng(24.7, 46.6))
      ..lose();
    await settle(tester);
    expect(find.text(s.locationOff), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    location.emit(const LatLng(24.8, 46.7));
    await settle(tester);
    expect(repository.sent.last, const LatLng(24.8, 46.7));
    await close(tester);
  });

  testWidgets('says what is missing to work while closed', (tester) async {
    final watch = FakeWatch();
    await open(tester, watch: watch);
    repository.members.add([
      person('نورة', isMe: true, at: const LatLng(24.7, 46.6)),
      person('سارة'),
    ]);
    location.emit(const LatLng(24.7, 46.6));
    await settle(tester);
    expect(watch.running, isTrue);
    await tester.tap(find.text(s.finishAlwaysOn));
    await settle(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text(s.allow).first);
      await settle(tester);
    }
    expect(find.text(s.alwaysOnDone), findsOneWidget);
    await store.leaveFamily();
    await settle(tester);
    expect(watch.running, isFalse);
    await close(tester);
  });

  testWidgets('nothing covers the buttons of a ringing call', (tester) async {
    await open(tester);
    await addFamily(tester);
    CallInfo from(String id, CallStatus status) => CallInfo(
          id: id,
          callerId: 'سارة',
          calleeId: 'نورة',
          status: status,
          at: DateTime.now(),
          isIncoming: true,
          offer: 'o',
        );
    repository.calls.add([
      from('new', CallStatus.ringing),
      from('old', CallStatus.missed),
    ]);
    await settle(tester);
    expect(find.byType(CallScreen), findsOneWidget);
    expect(find.text(s.missedCall('سارة')), findsNothing);
    await calls.hangUp();
    await settle(tester);
    await tester.tap(find.text(s.ok));
    await settle(tester);
    expect(find.text(s.missedCall('سارة')), findsOneWidget);
    await close(tester);
  });

  Future<FakePhoton> openMap(WidgetTester tester) async {
    final photon = FakePhoton();
    PlaceSearch.shared = photon.search;
    await open(tester);
    repository.members.add([
      person('نورة', isMe: true, at: const LatLng(24.7136, 46.6753)),
      person('سارة', at: const LatLng(24.7170, 46.6800)),
    ]);
    await settle(tester);
    return photon;
  }

  testWidgets('finds a place, and sends it to the family', (tester) async {
    await openMap(tester);
    await tester.tap(find.text(s.searchMap));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'panda');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    await tester.tap(find.text('Panda'));
    await settle(tester);
    expect(find.byType(SpotCard), findsOneWidget);
    await tester.tap(find.text(s.sendToFamily));
    await settle(tester);
    expect(repository.written.last, 'Panda');
    await tester.tap(find.byTooltip(s.close));
    await settle(tester);
    expect(find.text(s.whereAreYou), findsOneWidget);
    await close(tester);
  });

  testWidgets('finds a person by name', (tester) async {
    await openMap(tester);
    await tester.tap(find.text(s.searchMap));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'سار');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    await tester.tap(find.text('سارة'));
    await settle(tester);
    expect(find.byType(SearchScreen), findsNothing);
    await close(tester);
  });

  testWidgets('says when the search does not answer', (tester) async {
    final photon = await openMap(tester);
    photon.isDown = true;
    await tester.tap(find.text(s.searchMap));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'panda');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.text(s.searchFailed), findsOneWidget);
    photon.isDown = false;
    await tester.tap(find.text(s.tryAgain));
    await settle(tester);
    expect(find.text('Panda'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the map takes the whole screen, and back gives it back',
      (tester) async {
    await openMap(tester);
    await tester.tap(find.byTooltip(s.expandMap));
    await settle(tester);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text(s.whereAreYou), findsNothing);
    expect(find.byIcon(Icons.campaign_rounded), findsOneWidget);
    // Around everyone at once there is nothing to look for.
    expect(find.text(s.nearby(Nearby.food)), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(FamilyStrip),
        matching: find.text('سارة'),
      ),
    );
    await settle(tester);
    await tester.tap(find.text(s.nearby(Nearby.food)));
    await settle(tester);
    expect(find.text(s.noneNearby), findsOneWidget);
    expect(find.text(s.nearWhom('سارة')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.byTooltip(s.close));
    await settle(tester);
    expect(find.text(s.whereAreYou), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows a kind of place nearby, then one of them, then all again',
      (tester) async {
    await openMap(tester);
    await tester.tap(find.text('سارة').last);
    await settle(tester);
    await tester.ensureVisible(find.text(s.nearby(Nearby.pharmacy)));
    await tester.tap(find.text(s.nearby(Nearby.pharmacy)));
    await settle(tester);
    expect(find.text('Lemon Pharmacy'), findsOneWidget);
    await tester.tap(find.text('Lemon Pharmacy'));
    await settle(tester);
    expect(find.byType(SpotCard), findsOneWidget);
    await tester.tap(find.byTooltip(s.close));
    await settle(tester);
    expect(find.byType(NearbyCard), findsOneWidget);
    await close(tester);
  });

  testWidgets('looks around a pin, and goes back to it', (tester) async {
    await openMap(tester);
    await tester.longPressAt(const Offset(200, 330));
    await settle(tester);
    final chip = find.descendant(
      of: find.byType(SpotCard),
      matching: find.text(s.nearby(Nearby.pharmacy)),
    );
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await settle(tester);
    expect(find.text('Lemon Pharmacy'), findsOneWidget);
    await tester.tap(find.byTooltip(s.close));
    await settle(tester);
    expect(find.byType(SpotCard), findsOneWidget);
    await close(tester);
  });

  testWidgets('holding down on the map asks what is there', (tester) async {
    await openMap(tester);
    await tester.longPressAt(const Offset(200, 330));
    await settle(tester);
    expect(find.byType(SpotCard), findsOneWidget);
    expect(find.text('Panda'), findsWidgets);
    await close(tester);
  });

  testWidgets('an address is only looked up when asked for', (tester) async {
    final photon = await openMap(tester);
    await tester.tap(find.text('سارة').last);
    await settle(tester);
    expect(photon.asked, isEmpty);
    await tester.tap(find.text(s.whatAddress));
    await settle(tester);
    expect(photon.asked, hasLength(1));
    expect(find.textContaining('King Fahd Road'), findsOneWidget);
    await close(tester);
  });

  Future<void> addPlace(WidgetTester tester) async {
    repository.places.add([
      const Place(id: 's', name: 'المدرسة', center: LatLng(24.73, 46.69)),
    ]);
    await settle(tester);
  }

  testWidgets('a long place name stays clear of its bell and of the switch',
      (tester) async {
    const name = 'بيت الجدة أم عبدالرحمن الكبير في حي النرجس الجديد';
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openMap(tester);
    repository.places.add([
      for (var i = 0; i < 12; i++)
        Place(id: '$i', name: '$name $i', center: const LatLng(24.73, 46.69)),
    ]);
    await settle(tester);
    await tester.tap(find.text(s.places).last);
    await settle(tester);
    final words = tester.getRect(find.text('$name 0'));
    final bell = tester.getRect(find.byTooltip(s.alertsFor('$name 0')));
    expect(bell.inflate(8).overlaps(words), isFalse);
    final add = tester.getRect(find.byIcon(Icons.add_location_alt_rounded));
    final tab = tester.getRect(find.text(s.history).last);
    expect(words.top - tab.bottom, greaterThan(16));

    // To the very end: the last line comes out above the button.
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await settle(tester);
    }
    final last = tester.getRect(find.text('$name 11'));
    final button = tester.getRect(find.byIcon(Icons.add_location_alt_rounded));
    expect(add.height, button.height);
    expect(last.bottom, lessThan(button.top - 12));
    await close(tester);
  });

  testWidgets('sets off to a saved place, and is followed there',
      (tester) async {
    await openMap(tester);
    await addPlace(tester);
    await tester.tap(find.byTooltip(s.more));
    await settle(tester);
    await tester.tap(find.text(s.onMyWay));
    await settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'المدرسة'));
    await settle(tester);
    expect(repository.trips.single.$1, 'المدرسة');
    repository.plans.add(
      Plans(
        trips: [
          Trip(
            memberId: 'سارة',
            name: 'المدرسة',
            to: const LatLng(24.73, 46.69),
            radius: 150,
            startedAt: DateTime.now(),
          ),
        ],
      ),
    );
    await settle(tester);
    expect(find.textContaining(s.wayTo('المدرسة')), findsWidgets);
    await close(tester);
  });

  testWidgets('calls the family to a spot, and answers', (tester) async {
    await openMap(tester);
    await tester.longPressAt(const Offset(200, 330));
    await settle(tester);
    await tester.tap(find.text(s.meetHere));
    await settle(tester);
    await tester.tap(find.text(s.tellFamily));
    await settle(tester);
    expect(repository.meetups.single.$1, 'Panda');
    expect(repository.meetups.single.$3, isNull);
    repository.plans.add(
      const Plans(
        meetup: Meetup(
          name: 'Panda',
          position: LatLng(24.712, 46.672),
          at: null,
          madeBy: 'سارة',
          answers: {'سارة': true},
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.textContaining(s.comingCount(1)));
    await settle(tester);
    expect(find.text(s.endMeet), findsNothing);
    await tester.tap(find.text(s.cantCome));
    await settle(tester);
    expect(repository.coming, [false]);
    await close(tester);
  });

  testWidgets('asks for an alert when someone is late', (tester) async {
    await openMap(tester);
    await addPlace(tester);
    await tester.tap(find.text(s.places));
    await settle(tester);
    await tester.tap(find.text(s.checks));
    await settle(tester);
    await tester.tap(find.text(s.addCheck));
    await settle(tester);
    await tester.tap(find.text(s.weekday(5)));
    await tester.pump();
    await tester.ensureVisible(find.text(s.save));
    await tester.tap(find.text(s.save));
    await settle(tester);
    final check = repository.checks.single;
    expect((check.memberId, check.placeId, check.time), ('سارة', 's', '07:30'));
    expect(check.days, {7, 1, 2, 3, 4, 5});
    await close(tester);
  });

  testWidgets('the day route is off until I turn it on', (tester) async {
    await openMap(tester);
    await tester.tap(find.text(s.account));
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text(s.dayRoute),
      200,
      scrollable: find
          .descendant(
            of: find.byType(AccountScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await settle(tester);
    await tester.tap(find.text(s.dayRoute));
    await settle(tester);
    expect(find.text(s.routeOffer), findsOneWidget);
    await tester.tap(find.text(s.shareRoute));
    await settle(tester);
    expect(repository.routeSharing, [true]);
    await close(tester);
  });

  testWidgets('the family sheet follows the finger', (tester) async {
    await openMap(tester);
    final button = find.widgetWithText(FilledButton, s.whereAreYou);
    final name = find.byIcon(Icons.keyboard_arrow_up_rounded);
    double top() => tester.getTopLeft(name).dy;
    final rest = top();
    final finger = await tester.startGesture(tester.getCenter(name));
    await finger.moveBy(const Offset(0, -30));
    await tester.pump();
    await finger.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(top(), lessThan(rest - 10));
    await finger.moveBy(const Offset(0, -300));
    await tester.pump();
    await finger.up();
    await settle(tester);
    expect(find.text(s.mine('نورة')), findsOneWidget);
    // And all the way down leaves only the map.
    await tester.fling(name, const Offset(0, 90), 1500);
    await settle(tester);
    expect(find.text(s.mine('نورة')), findsNothing);
    expect(top(), closeTo(rest, 1));
    await tester.fling(name, const Offset(0, 90), 1500);
    await settle(tester);
    expect(button, findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(button, findsOneWidget);
    await close(tester);
  });

  testWidgets('my messages are on the right, in Arabic too', (tester) async {
    await openMap(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    final field = tester.getRect(find.byType(TextField));
    final clip = tester.getRect(find.byTooltip(s.attach));
    final button = tester.getRect(find.byTooltip(s.recordVoice));
    expect(button.left, greaterThan(clip.right));
    expect(clip.left, greaterThanOrEqualTo(field.right));
    expect(clip.center.dy, closeTo(button.center.dy, 0.5));
    expect(field.center.dy, closeTo(button.center.dy, 1));
    expect(button.height, 52);
    await close(tester);
  });

  testWidgets('the day route starts by itself, and can be stopped at once', (
    tester,
  ) async {
    settings.routeTold = false;
    await openMap(tester);
    expect(repository.routeSharing, [true]);
    expect(find.text(s.routeIsOn), findsOneWidget);
    await tester.tap(find.text(s.stopForMe));
    await settle(tester);
    expect(repository.routeSharing, [true, false]);
    expect(settings.routeTold, isTrue);
    await close(tester);
  });

  testWidgets('someone else cannot turn my route on', (tester) async {
    await openMap(tester);
    await tester.tap(find.text('سارة').last);
    await settle(tester);
    await tester.ensureVisible(find.text(s.dayRoute));
    await tester.tap(find.text(s.dayRoute));
    await settle(tester);
    expect(find.text(s.routeOffFor('سارة')), findsOneWidget);
    expect(find.text(s.shareRoute), findsNothing);
    await close(tester);
  });

  testWidgets('records and sends a voice note, or drops it', (tester) async {
    final recorder = FakeRecorder();
    VoiceRecorder.create = () => recorder;
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    await tester.tap(find.byTooltip(s.recordVoice));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip(s.send));
    await settle(tester);
    final (kind, bytes, seconds) = repository.mediaSent.single;
    expect((kind, bytes), (MediaKind.voice, 900));
    expect(seconds, greaterThanOrEqualTo(2));
    await tester.tap(find.byTooltip(s.recordVoice));
    await settle(tester);
    await tester.tap(find.byTooltip(s.cancel));
    await settle(tester);
    expect(recorder.cancelled, isTrue);
    expect(repository.mediaSent, hasLength(1));
    await close(tester);
  });

  testWidgets('says when the microphone is not allowed', (tester) async {
    VoiceRecorder.create = () => FakeRecorder()..allowed = false;
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    await tester.tap(find.byTooltip(s.recordVoice));
    await settle(tester);
    expect(find.text(s.voiceNoMic), findsOneWidget);
    expect(find.byTooltip(s.recordVoice), findsOneWidget);
    await close(tester);
  });

  testWidgets('shows photos, voice notes, and what is no longer kept',
      (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.kept[7] = drawnPhoto();
    FamilyMessage media(int id, MediaKind kind) => FamilyMessage(
          id: id,
          kind: MessageKind.text,
          memberId: 'سارة',
          memberName: 'سارة',
          at: DateTime.now(),
          text: '📷',
          media: kind,
          seconds: 65,
        );
    repository.chat.add([
      media(8, MediaKind.photo),
      media(7, MediaKind.photo),
    ]);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    expect(find.byType(PhotoThumb), findsOneWidget);
    expect(find.text(s.mediaGone), findsOneWidget);
    // Writing, then looking at a photo: the keyboard doesn't come back after.
    await tester.tap(find.byType(TextField));
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byType(PhotoThumb));
    await settle(tester);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    // The photo has the whole screen, not a corner of it.
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(tester.getSize(find.byType(InteractiveViewer)), screen);
    final shown = find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(Image),
    );
    expect(tester.getSize(shown), screen);
    await tester.tap(find.byTooltip(s.close));
    await settle(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.byType(TextField));
    await settle(tester);
    await tester.tap(find.text('سارة').first);
    await settle(tester);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.text(s.familyChat));
    await settle(tester);
    repository.kept[9] = drawnPhoto();
    repository.chat.add([media(9, MediaKind.voice)]);
    await settle(tester);
    expect(find.text('1:05'), findsOneWidget);
    await close(tester);
  });

  FamilyMessage direct(int id, String text, {bool isMine = false}) =>
      FamilyMessage(
        id: id,
        kind: MessageKind.text,
        memberId: isMine ? 'نورة' : 'سارة',
        memberName: '',
        at: DateTime.now(),
        text: text,
        isMine: isMine,
        withId: 'سارة',
      );

  testWidgets('a private chat stays apart from the family', (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.direct.add([]);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    // A draft for everyone stays with everyone.
    await tester.enterText(find.byType(TextField), 'للكل');
    await tester.tap(find.text('سارة'));
    await settle(tester);
    expect(find.text(s.privateNote('سارة')), findsOneWidget);
    expect(find.text('للكل'), findsNothing);
    await tester.enterText(find.byType(TextField), 'بيننا');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    expect(repository.written, ['بيننا']);
    expect(repository.sentTo, ['سارة']);

    repository.direct.add([direct(9, 'أبشر'), direct(8, 'بيننا', isMine: true)]);
    await settle(tester);
    expect(find.text('أبشر'), findsOneWidget);
    expect(repository.directRead, [('سارة', 9)]);
    expect(repository.read, isEmpty);

    await tester.tap(find.text(s.familyChat));
    await settle(tester);
    expect(find.text('أبشر'), findsNothing);
    expect(find.text('للكل'), findsOneWidget);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    expect(repository.sentTo, ['سارة', null]);
    await close(tester);
  });

  testWidgets('a private message is announced, and opens its own chat',
      (tester) async {
    await open(tester);
    await addFamily(tester);
    repository.direct.add([]);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    // Reading the family's chat isn't reading this one.
    repository.direct.add([direct(9, 'وينك؟')]);
    await settle(tester);
    expect(alerts.shown.single.$2, s.privately('سارة'));
    expect(find.text('${s.privately('سارة')}: وينك؟'), findsOneWidget);
    expect(find.widgetWithText(Badge, '1'), findsWidgets);
    expect(repository.directRead, isEmpty);
    await tester.tap(find.widgetWithText(SnackBarAction, s.chat));
    await settle(tester);
    expect(find.text(s.privateNote('سارة')), findsOneWidget);
    expect(repository.directRead, [('سارة', 9)]);
    expect(find.widgetWithText(Badge, '1'), findsNothing);
    // Back goes to the family's chat first.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text(s.chatNote), findsOneWidget);
    await close(tester);
  });

  testWidgets('a voice note begun for one person never goes to another',
      (tester) async {
    final recorder = FakeRecorder();
    VoiceRecorder.create = () => recorder;
    await open(tester);
    await addFamily(tester);
    await tester.tap(find.text(s.chat));
    await settle(tester);
    await tester.tap(find.text('سارة'));
    await settle(tester);
    await tester.tap(find.byTooltip(s.recordVoice));
    await settle(tester);
    await tester.tap(find.text(s.familyChat));
    await settle(tester);
    expect(recorder.cancelled, isTrue);
    expect(find.byTooltip(s.recordVoice), findsOneWidget);
    expect(repository.mediaSent, isEmpty);
    await close(tester);
  });

  testWidgets('a place shared from Google Maps is ready to save',
      (tester) async {
    MapLinks.shared = MapLinks(
      inBrowser: false,
      client: MockClient(
        (_) async => http.Response(
          '',
          302,
          headers: {
            'location': 'https://www.google.com/maps/place/X/@24.7,46.6,17z',
          },
        ),
      ),
    );
    await open(tester);
    await addFamily(tester);
    final shell = tester.state<ShellScreenState>(find.byType(ShellScreen));
    unawaited(shell.saveShared('بيت عمي\nhttps://maps.app.goo.gl/abc'));
    await settle(tester);
    expect(find.text(s.openingLink), findsNothing);
    expect(find.byType(PlaceEditor), findsOneWidget);
    // Its icon follows the name, and another is easy to find.
    await tester.ensureVisible(find.text(s.iconAndColor));
    await tester.tap(find.text(s.iconAndColor));
    await settle(tester);
    expect(find.text(s.iconGroup(IconGroup.homes)), findsOneWidget);
    expect(find.byIcon(Icons.villa_rounded), findsWidgets);
    await tester.scrollUntilVisible(
      find.byIcon(Icons.apartment_rounded),
      80,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.byIcon(Icons.apartment_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.apartment_rounded));
    await tester.pump();
    await tester.tap(find.text(s.savePlace));
    await settle(tester);
    final saved = repository.saved.single;
    expect((saved.name, saved.icon), ('بيت عمي', 'apartment'));
    expect(saved.center, const LatLng(24.7, 46.6));

    unawaited(shell.saveShared('no link'));
    await settle(tester);
    expect(find.text(s.noMapLink), findsOneWidget);
    expect(find.byType(PlaceEditor), findsNothing);
    await close(tester);
  });

  testWidgets('each alert can have a sound of its own', (tester) async {
    await open(tester);
    await addFamily(tester);
    final shell = tester.element(find.byType(ShellScreen));
    unawaited(
      Navigator.of(shell).push(
        MaterialPageRoute<void>(builder: (_) => const SoundsScreen()),
      ),
    );
    await settle(tester);
    await tester.tap(find.text(s.soundName('harp')));
    await tester.tap(find.text(s.soundFor(SoundKind.ring)));
    await settle(tester);
    await tester.tap(find.text(s.soundName('bell')));
    await settle(tester);
    expect(alerts.previews, [
      (SoundKind.chat, 'harp'),
      (SoundKind.ring, 'bell'),
    ]);
    final settings = AppScope.read(shell);
    expect(settings.soundOf(SoundKind.chat), 'harp');
    expect(settings.soundOf(SoundKind.ring), 'bell');
    expect(settings.soundOf(SoundKind.place), mixedSounds);
    await close(tester);
  });
}
