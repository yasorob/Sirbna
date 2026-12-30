import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> newVoiceFile() async =>
    '${(await getTemporaryDirectory()).path}/voice.m4a';

Future<void> dropVoiceFile(String path) async {
  try {
    await File(path).delete();
  } on Object {
    // The next recording writes over it.
  }
}
