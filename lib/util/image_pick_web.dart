import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get imagePickSupported => true;

/// Opens the photo picker (camera or library on a phone), downscales the
/// picture so its longest side is at most [maxSide] px and returns it as JPEG
/// bytes, or null when the user cancels. Big phone photos are never sent as is.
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

  Future<void> read() async {
    final f = input.files?.item(0);
    if (f == null) {
      finish(null);
      return;
    }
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
      final canvas =
          web.document.createElement('canvas') as web.HTMLCanvasElement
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
      finish(buf.asUint8List());
    } catch (e) {
      finish(null, e);
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      read();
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
