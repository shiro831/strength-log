import 'dart:typed_data';

/// File save/open is only wired up for the web build. Elsewhere the app falls
/// back to copy / paste of the backup text.
bool get fileIoSupported => false;

Future<void> downloadTextFile(String name, String content) async {}

Future<void> downloadBytesFile(
  String name,
  Uint8List bytes,
  String mime,
) async {}

Future<String?> pickTextFile() async => null;
