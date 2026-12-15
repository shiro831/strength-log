import 'package:flutter/widgets.dart';

export 'image_pick_stub.dart'
    if (dart.library.js_interop) 'image_pick_web.dart';

/// Where on screen (logical px) [context]'s widget sits; the phone's photo
/// menu is shown right there.
Rect? anchorOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize || !box.attached) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
