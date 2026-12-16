import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

bool get imagePickSupported => true;

/// Reads [f], downscales it so the longest side is at most [maxSide] px and
/// returns JPEG bytes. Big phone photos are never used as they are.
Future<Uint8List> _jpegFrom(web.File f, int maxSide) async {
  final url = web.URL.createObjectURL(f);
  try {
    final img = web.document.createElement('img') as web.HTMLImageElement;
    final loaded = Completer<void>();
    img.addEventListener(
      'load',
      ((web.Event _) {
        if (!loaded.isCompleted) loaded.complete();
      }).toJS,
    );
    img.addEventListener(
      'error',
      ((web.Event _) {
        if (!loaded.isCompleted) {
          loaded.completeError(StateError('This image cannot be read.'));
        }
      }).toJS,
    );
    img.src = url;
    await loaded.future;

    final w = img.naturalWidth;
    final h = img.naturalHeight;
    if (w <= 0 || h <= 0) throw StateError('This image cannot be read.');
    final scale = (w > h ? w : h) > maxSide ? maxSide / (w > h ? w : h) : 1.0;
    final cw = (w * scale).round();
    final ch = (h * scale).round();
    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
      ..width = cw
      ..height = ch;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    // White behind transparent PNGs, otherwise they turn black as JPEG.
    ctx.fillStyle = '#ffffff'.toJS;
    ctx.fillRect(0, 0, cw, ch);
    ctx.drawImage(img, 0, 0, cw, ch);

    final blobDone = Completer<web.Blob?>();
    canvas.toBlob(
      ((web.Blob? b) => blobDone.complete(b)).toJS,
      'image/jpeg',
      0.82.toJS,
    );
    final blob = await blobDone.future;
    if (blob == null) throw StateError('Could not encode the image.');
    final buf = (await blob.arrayBuffer().toDart).toDart;
    return buf.asUint8List();
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

/// A transparent, real `<input type=file>` that fills its parent. The user's
/// finger lands on it directly, so iOS shows its photo menu (take photo /
/// library / files) right at that spot instead of at the top of the screen.
Widget nativePhotoInput({
  required void Function(Uint8List jpeg) onPicked,
  required void Function(Object error) onError,
  int maxSide = 1024,
}) {
  return HtmlElementView.fromTagName(
    tagName: 'input',
    onElementCreated: (Object el) {
      final input = el as web.HTMLInputElement
        ..type = 'file'
        ..accept = 'image/*';
      input.style
        ..width = '100%'
        ..height = '100%'
        ..margin = '0'
        ..padding = '0'
        ..border = '0'
        ..opacity = '0'
        ..cursor = 'pointer'
        ..backgroundColor = 'transparent'
        ..setProperty('-webkit-tap-highlight-color', 'transparent')
        ..setProperty('-webkit-appearance', 'none');
      input.addEventListener(
        'change',
        ((web.Event _) {
          final f = input.files?.item(0);
          if (f == null) return;
          _jpegFrom(f, maxSide).then(onPicked, onError: onError);
          // Lets the same photo be chosen again next time.
          input.value = '';
        }).toJS,
      );
    },
  );
}

/// Opens the photo picker from code (needs a fresh user tap). Used where no
/// widget can sit under the finger. Returns null when cancelled.
Future<Uint8List?> pickImageJpeg({int maxSide = 1024}) {
  final c = Completer<Uint8List?>();
  // Attached to the page: iOS Safari may drop a detached input before it fires.
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = 'image/*'
    ..style.display = 'none';
  web.document.body!.append(input);

  void finish(Uint8List? v, [Object? error]) {
    if (c.isCompleted) return;
    input.remove();
    if (error != null) {
      c.completeError(error);
    } else {
      c.complete(v);
    }
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final f = input.files?.item(0);
      if (f == null) {
        finish(null);
        return;
      }
      _jpegFrom(
        f,
        maxSide,
      ).then(finish, onError: (Object e) => finish(null, e));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      finish(null);
    }).toJS,
  );
  input.click();
  return c.future;
}
