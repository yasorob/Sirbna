import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'data/alert_player.dart';
import 'data/app_settings.dart';
import 'data/background_watch.dart';
import 'data/call_controller.dart';
import 'data/call_keeper.dart';
import 'data/call_engine.dart';
import 'data/family_store.dart';
import 'data/location_service.dart';
import 'data/seen_alerts.dart';
import 'data/supabase_config.dart';
import 'data/supabase_family_repository.dart';
import 'data/update_check.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Alexandria'], text);
  });
  UpdateCheck.enabled = true;
  CallKeeper.enabled = true;
  final settings = await AppSettings.load();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  final watch = BackgroundWatch.ofThisPhone(settings);
  final repository = SupabaseFamilyRepository(Supabase.instance.client);
  final store = FamilyStore(
    repository: repository,
    location: DeviceLocationService(settings, watch),
    seenAlerts: PrefsSeenAlerts(),
  );
  unawaited(store.load());
  runApp(
    SirbnaApp(
      store: store,
      settings: settings,
      calls: CallController(repository: repository, newEngine: WebRtcEngine.new),
      alerts: DeviceAlertPlayer(settings, watch),
      watch: watch,
      splash: true,
    ),
  );
}
