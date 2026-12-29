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
import 'package:sirbna/widgets/member_pin.dart';

import 'fakes.dart';

void main() {
  late FakeRepository repository;
  late FamilyStore store;

  setUp(() {
    repository = FakeRepository();
    store = FamilyStore(repository: repository, location: FakeLocation());
  });

  Member person(String id, {bool isMe = false, LatLng? at}) => Member(
        id: id,
        name: id,
        position: at,
        updatedAt: at == null ? null : DateTime.now(),
        isMe: isMe,
      );

  FamilyMessage message(MessageKind kind, {String? text}) => FamilyMessage(
        id: 1,
        kind: kind,
        memberName: 'سارة',
        at: DateTime.now(),
        text: text,
      );

  /// Opens the app at a phone's size.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await store.load();
    await tester.pumpWidget(SirbnaApp(store: store));
    await tester.pump();
    await tester.pump();
  }

  /// Stops the timers before the test ends.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.pump(const Duration(minutes: 1));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('a new family needs both names, then opens', (tester) async {
    await open(tester);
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
    await open(tester);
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
    await repository.createFamily('عيلتنا', 'نورة');
    await open(tester);
    repository.members.add([person('نورة', isMe: true)]);
    await settle(tester);

    final card = find
        .ancestor(of: find.text('عيلتنا'), matching: find.byType(Material))
        .first;
    expect(tester.getSize(card).height, lessThan(120));

    await tester.tap(find.text('ادعُ العيلة'));
    await settle(tester);
    expect(find.byType(InviteScreen), findsOneWidget);
    expect(find.text('AB12CD34EF'), findsOneWidget);
    await close(tester);
  });

  testWidgets('pins at nearly the same spot do not overlap', (tester) async {
    await repository.createFamily('عيلتنا', 'نورة');
    await open(tester);
    repository.members.add([
      person('نورة', isMe: true, at: const LatLng(24.7743, 46.6386)),
      person('سارة', at: const LatLng(24.7748, 46.6388)),
      person('خالد'),
    ]);
    await settle(tester);
    final pins = find.byType(MemberPin);
    expect(pins, findsNWidgets(2));
    // The first pin is where the person is, and the other moves aside.
    final gap = tester.getCenter(pins.first).dx - tester.getCenter(pins.last).dx;
    expect(gap.abs(), greaterThan(40));
    await close(tester);
  });

  testWidgets('answers a question from the family', (tester) async {
    await repository.createFamily('عيلتنا', 'نورة');
    await open(tester);
    repository.messages.add(message(MessageKind.ask));
    await settle(tester);
    await tester.tap(find.text('بالبيت'));
    await settle(tester);
    expect(repository.replies, ['بالبيت']);
    await close(tester);
  });

  testWidgets('a call for help fills the screen', (tester) async {
    await repository.createFamily('عيلتنا', 'نورة');
    await open(tester);
    repository.messages.add(message(MessageKind.sos));
    await settle(tester);
    expect(find.byType(SosAlertScreen), findsOneWidget);
    expect(find.text('نداء نجدة من سارة'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the emergency button needs a three second hold', (tester) async {
    await repository.createFamily('عيلتنا', 'نورة');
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
    await close(tester);
  });
}
