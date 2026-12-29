import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/family_store.dart';
import 'data/location_service.dart';
import 'data/seen_alerts.dart';
import 'data/supabase_config.dart';
import 'data/supabase_family_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Alexandria'], text);
  });
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  final store = FamilyStore(
    repository: SupabaseFamilyRepository(Supabase.instance.client),
    location: DeviceLocationService(),
    seenAlerts: PrefsSeenAlerts(),
  );
  unawaited(store.load());
  runApp(SirbnaApp(store: store));
}
