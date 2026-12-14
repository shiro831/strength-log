import 'dart:typed_data';

/// Photo picking is only wired up for the web build.
bool get imagePickSupported => false;

Future<Uint8List?> pickImageJpeg({int maxSide = 1024}) async => null;
