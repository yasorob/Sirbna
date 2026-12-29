import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/screens/map_screen.dart';
import 'package:sirbna/screens/welcome_screen.dart';

import 'fakes.dart';

void main() {
  testWidgets('the welcome screen asks for a family name', (tester) async {
    final store = FamilyStore(
      repository: FakeRepository(),
      storage: MemoryStorage(),
      location: FakeLocation(),
    );
    await store.load();
    await tester.pumpWidget(SirbnaApp(store: store));

    expect(find.byType(WelcomeScreen), findsOneWidget);
    await tester.ensureVisible(find.text('ابدأ السرب'));
    await tester.tap(find.text('ابدأ السرب'));
    await tester.pump();
    expect(find.text('اكتبوا اسم للعيلة'), findsOneWidget);
    expect(store.familyName, isNull);
  });

  testWidgets('the family card does not cover the map', (tester) async {
    final repository = FakeRepository();
    final store = FamilyStore(
      repository: repository,
      storage: MemoryStorage(),
      location: FakeLocation(),
    );
    await store.createFamily('عيلتنا');
    await store.start();
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: const MaterialApp(home: Scaffold(body: MapScreen())),
      ),
    );
    repository.emit([
      Member(
        id: 'me',
        name: 'أنا',
        position: const LatLng(24.7743, 46.6386),
        updatedAt: DateTime.now(),
        isMe: true,
      ),
    ]);
    await tester.pump();
    await tester.pump();

    final card = find
        .ancestor(of: find.text('عيلتنا'), matching: find.byType(Material))
        .first;
    expect(tester.getSize(card).height, lessThan(120));
  });
}
