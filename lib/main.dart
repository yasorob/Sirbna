import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/demo_family_repository.dart';
import 'data/family_store.dart';
import 'data/local_storage.dart';
import 'data/location_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Alexandria'], text);
  });
  final store = FamilyStore(
    // Swap this for the Supabase repository once the project exists.
    repository: DemoFamilyRepository(),
    storage: PrefsStorage(),
    location: DeviceLocationService(),
  );
  await store.load();
  runApp(SirbnaApp(store: store));
}
