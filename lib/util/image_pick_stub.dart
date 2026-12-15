import 'dart:typed_data';
import 'dart:ui' show Rect;

/// Photo picking is only wired up for the web build.
bool get imagePickSupported => false;

Future<Uint8List?> pickImageJpeg({int maxSide = 1024, Rect? anchor}) async =>
    null;
