import 'package:flutter_test/flutter_test.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/data/family_store.dart';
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
}
