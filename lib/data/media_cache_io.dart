import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Photos and voice notes that this phone has already fetched, so that each
/// comes over the network once. The system clears it when space runs low.
Future<File> _file(String name) async {
  final folder = Directory('${(await getTemporaryDirectory()).path}/chat');
  await folder.create(recursive: true);
  return File('${folder.path}/$name');
}

Future<Uint8List?> readKept(String name) async {
  try {
    final file = await _file(name);
    return await file.exists() ? await file.readAsBytes() : null;
  } on Object {
    return null;
  }
}

Future<void> keep(String name, Uint8List bytes) async {
  try {
    await (await _file(name)).writeAsBytes(bytes, flush: true);
  } on Object {
    // Then it is fetched again next time.
  }
}
