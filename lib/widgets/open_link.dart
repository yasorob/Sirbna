import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';

/// Opens another app, such as the dialer, WhatsApp or a map.
Future<void> openLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    opened = false;
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(s.cantOpen)));
}

Uri phoneLink(String number) => Uri(scheme: 'tel', path: number);

/// WhatsApp wants the number with its country code. A Saudi number written the
/// local way gets it added.
Uri whatsAppLink(String number) {
  var digits = number.replaceAll(RegExp('[^0-9]'), '');
  if (digits.startsWith('00')) {
    digits = digits.substring(2);
  } else if (digits.startsWith('05')) {
    digits = '966${digits.substring(1)}';
  }
  return Uri.https('wa.me', '/$digits');
}

Uri whatsAppShare(String text) => Uri.https('wa.me', '/', {'text': text});

Uri googleSearchLink(String words) => Uri.https(
      'www.google.com',
      '/maps/search/',
      {'api': '1', 'query': words},
    );

Uri directionsLink(LatLng to) => Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${to.latitude},${to.longitude}',
    });
