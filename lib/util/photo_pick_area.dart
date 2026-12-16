import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'image_pick.dart';

/// Makes [child] (a button that only LOOKS like a button) the place where the
/// phone's photo menu opens. On the web the finger lands on a real, invisible
/// file input laid over [child], so iOS shows its menu right there. Elsewhere
/// (and in tests, via [testPicker]) a normal tap calls the picker.
class PhotoPickArea extends StatelessWidget {
  const PhotoPickArea({
    super.key,
    required this.child,
    required this.onPicked,
    required this.onError,
    this.testPicker,
  });

  final Widget child;
  final void Function(Uint8List jpeg) onPicked;
  final void Function(Object error) onError;
  final Future<Uint8List?> Function()? testPicker;

  Future<void> _tap() async {
    try {
      final bytes = await (testPicker ?? pickImageJpeg)();
      if (bytes != null) onPicked(bytes);
    } catch (e) {
      onError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final native = testPicker == null && imagePickSupported;
    return Stack(
      children: [
        IgnorePointer(child: child),
        Positioned.fill(
          child: native
              ? nativePhotoInput(onPicked: onPicked, onError: onError)
              : GestureDetector(behavior: HitTestBehavior.opaque, onTap: _tap),
        ),
      ],
    );
  }
}
