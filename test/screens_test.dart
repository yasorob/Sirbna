@Tags(['screens'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sirbna/app.dart';
import 'package:sirbna/data/family_store.dart';
import 'package:sirbna/data/models.dart';
import 'package:sirbna/screens/help_screen.dart';
import 'package:sirbna/screens/invite_screen.dart';
import 'package:sirbna/screens/sos_screen.dart';
import 'package:sirbna/widgets/base_map.dart';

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

  testWidgets('screens', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final repository = FakeRepository();
    final store = FamilyStore(
      repository: repository,
      location: FakeLocation(),
      seenAlerts: MemorySeenAlerts(),
    );
    final now = DateTime.now();

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> shoot(String name) async {
      await settle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('screens/$name.png'),
      );
    }

    Future<void> openApp() => tester.pumpWidget(SirbnaApp(store: store));

    await store.load();
    await openApp();
    await shoot('1-welcome');

    await repository.createFamily('عيلة أبو خالد', 'نورة');
    await store.load();
    await settle();
    repository.places.add([
      const Place(
        id: 'h',
        name: 'البيت',
        center: LatLng(24.7743, 46.6386),
      ),
      const Place(
        id: 's',
        name: 'المدرسة',
        center: LatLng(24.7812, 46.6502),
        alerts: false,
      ),
    ]);
    repository.members.add([
      Member(
        id: 'me',
        name: 'نورة',
        isMe: true,
        position: const LatLng(24.7743, 46.6386),
        updatedAt: now,
        battery: 76,
      ),
      Member(
        id: 'dad',
        name: 'أبوي',
        position: const LatLng(24.77434, 46.63862),
        updatedAt: now,
        battery: 62,
      ),
      Member(
        id: 'sara',
        name: 'سارة',
        position: const LatLng(24.7812, 46.6502),
        updatedAt: now.subtract(const Duration(minutes: 4)),
        battery: 14,
      ),
    ]);
    repository.events.add([
      for (final (i, (name, place, type, hours)) in [
        ('أبوي', 'البيت', EventType.arrived, 1),
        ('سارة', 'المدرسة', EventType.arrived, 8),
        ('سارة', 'البيت', EventType.left, 9),
        ('أبوي', 'البيت', EventType.left, 30),
      ].indexed)
        FamilyEvent(
          id: 10 - i,
          memberName: name,
          placeName: place,
          type: type,
          at: now.subtract(Duration(hours: hours)),
        ),
    ]);
    await shoot('2-map');

    await tester.tap(find.text('وينكم؟'));
    await settle();
    repository.messages.add(
      FamilyMessage(
        id: 1,
        kind: MessageKind.reply,
        memberId: 'dad',
        memberName: 'أبوي',
        at: now,
        text: 'بالبيت',
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    await shoot('3-ask');
    await tester.tap(find.text('تمام'));
    await settle();

    await tester.tap(find.text('الأماكن'));
    await shoot('4-places');
    await tester.tap(find.text('السجل'));
    await shoot('5-history');
    await tester.tap(find.text('الإعدادات'));
    await shoot('6-settings');

    repository.events.add([
      FamilyEvent(
        id: 99,
        memberName: 'سارة',
        placeName: 'البيت',
        type: EventType.arrived,
        at: now,
      ),
    ]);
    await shoot('7-arrival');
    await tester.tap(find.text('تمام'));
    await settle();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    for (final (name, screen) in [
      ('8-invite', const InviteScreen()),
      ('9-help', const HelpScreen()),
      ('10-sos', const SosScreen()),
    ]) {
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
      await shoot(name);
      navigator.pop();
      await settle();
    }

    repository.calls.add([
      FamilyMessage(
        id: 5,
        kind: MessageKind.sos,
        memberId: 'sara',
        memberName: 'سارة',
        at: now,
        position: const LatLng(24.7812, 46.6502),
      ),
    ]);
    await shoot('11-sos-alert');

    await tester.pumpWidget(const SizedBox());
    store.dispose();
    await tester.pump(const Duration(minutes: 1));
  });
}
