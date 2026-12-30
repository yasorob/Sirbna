import 'dart:typed_data';

/// A browser keeps nothing here.
Future<Uint8List?> readKept(String name) async => null;

Future<void> keep(String name, Uint8List bytes) async {}
