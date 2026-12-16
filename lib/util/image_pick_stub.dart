import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Photo picking is only wired up for the web build.
bool get imagePickSupported => false;

Future<Uint8List?> pickImageJpeg({int maxSide = 1024}) async => null;

Widget nativePhotoInput({
  required void Function(Uint8List jpeg) onPicked,
  required void Function(Object error) onError,
  int maxSide = 1024,
}) => const SizedBox.shrink();
