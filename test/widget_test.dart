import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/data/family_repository.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/screens/invite_screen.dart';
import 'package:sirbna/screens/shell_screen.dart';
import 'package:sirbna/screens/sos_alert_screen.dart';
import 'package:sirbna/screens/sos_screen.dart';
import 'package:sirbna/widgets/base_map.dart';
import 'package:sirbna/widgets/member_pin.dart';

import 'fakes.dart';

void main() {
  late FakeRepository repository;
  late FamilyStore store;

  setUp(() {
    BrandTiles.hidden = true;
    repository = FakeRepository();
    store = FamilyStore(
      repository: repository,
      location: FakeLocation(),
      seenAlerts: MemorySeenAlerts(),
    );
  });

  Member person(String id, {bool isMe = false, LatLng? at}) => Member(
        id: id,
        name: id,
        position: at,
        updatedAt: at == null ? null : DateTime.now(),
        isMe: isMe,
      );

  FamilyMessage message(
    MessageKind kind, {
    String? text,
    bool isMine = false,
  }) =>
      FamilyMessage(
        id: 1,
        kind: kind,
        memberId: 'سارة',
        memberName: 'سارة',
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
  Future<void> open(WidgetTester tester, {bool inFamily = true}) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    if (inFamily) await repository.createFamily('عيلتنا', 'نورة');
    await store.load();
    await tester.pumpWidget(SirbnaApp(store: store));
    await settle(tester);
  }

  /// Stops the timers before the test ends.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('a new family needs both names, then opens', (tester) async {
    await open(tester, inFamily: false);
    await tester.tap(find.text('ابدأ السرب'));
    await tester.pump();
    expect(find.text('اكتب اسمك واسم العيلة'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'نورة');
    await tester.enterText(find.byType(TextField).last, 'عيلتنا');
    await tester.tap(find.text('ابدأ السرب'));
    await settle(tester);
    expect(find.byType(ShellScreen), findsOneWidget);
    await close(tester);
  });

  testWidgets('a wrong invite code is explained', (tester) async {
    await open(tester, inFamily: false);
    await tester.tap(find.text('عندي رمز'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'سارة');
    await tester.enterText(find.byType(TextField).last, 'NOPE');
    repository.error = FamilyError.badCode;
    await tester.tap(find.text('انضم للسرب'));
    await tester.pump();
    await tester.pump();
    expect(
      find.text(const FamilyException(FamilyError.badCode).message),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('someone alone is offered the invite code', (tester) async {
    await open(tester);
    repository.members.add([person('نورة', isMe: true)]);
    await settle(tester);
    await tester.tap(find.text('ادعُ العيلة'));
    await settle(tester);
    expect(find.byType(InviteScreen), findsOneWidget);
    expect(find.text('AB12CD34EF'), findsOneWidget);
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
    repository.members.add([
      person('نورة', isMe: true),
      person('سارة'),
    ]);
    await settle(tester);
    await tester.tap(find.text('وينكم؟'));
    await settle(tester);
    expect(find.text('ننتظر الرد...'), findsOneWidget);
    repository.messages.add(message(MessageKind.reply, text: 'بالدوام'));
    await settle(tester);
    expect(find.text('ننتظر الرد...'), findsNothing);
    expect(find.text('بالدوام'), findsWidgets);
    await close(tester);
  });

  testWidgets('answers a question from the family', (tester) async {
    await open(tester);
    repository.messages.add(message(MessageKind.ask));
    await settle(tester);
    await tester.tap(find.text('بالبيت'));
    await settle(tester);
    expect(repository.replies, ['بالبيت']);
    await close(tester);
  });

  testWidgets('an arrival can be greeted', (tester) async {
    await open(tester);
    repository.events.add([]);
    await settle(tester);
    repository.events.add([
      FamilyEvent(
        id: 1,
        memberName: 'سارة',
        placeName: 'البيت',
        type: EventType.arrived,
        at: DateTime.now(),
      ),
    ]);
    await settle(tester);
    await tester.tap(find.text('الحمد لله على السلامة'));
    await settle(tester);
    expect(repository.replies, ['الحمد لله على السلامة']);
    await close(tester);
  });

  testWidgets('a closed call for help does not come back', (tester) async {
    await open(tester);
    final call = message(MessageKind.sos);
    repository.calls.add([call]);
    await settle(tester);
    expect(find.text('نداء نجدة من سارة'), findsOneWidget);
    await tester.tap(find.text('شفته، سكّر التنبيه'));
    await settle(tester);
    repository.calls.add([call]);
    await settle(tester);
    expect(find.byType(SosAlertScreen), findsNothing);
    await close(tester);
  });

  testWidgets('a cancelled call for help turns calm', (tester) async {
    await open(tester);
    repository.calls.add([message(MessageKind.sos)]);
    await settle(tester);
    repository.calls.add([]);
    await settle(tester);
    expect(find.text('نداء نجدة من سارة'), findsNothing);
    expect(find.text('انتهى نداء سارة'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the emergency button needs a three second hold', (tester) async {
    await open(tester);
    await tester.pumpWidget(
      StoreScope(store: store, child: const MaterialApp(home: SosScreen())),
    );
    final button = tester.getCenter(find.byIcon(Icons.sos));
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

    repository.calls.add([message(MessageKind.sos, isMine: true)]);
    await settle(tester);
    expect(find.text('أنا بخير، ألغِ النداء'), findsOneWidget);
    await close(tester);
  });
}
