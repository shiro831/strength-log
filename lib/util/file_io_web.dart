import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get fileIoSupported => true;

Future<void> downloadTextFile(String name, String content) async {
  final blob = web.Blob(
    [content.toJS].toJS,
    web.BlobPropertyBag(type: 'application/json'),
  );
  final url = web.URL.createObjectURL(blob);
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}

Future<void> downloadBytesFile(
  String name,
  Uint8List bytes,
  String mime,
) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final a = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = name;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}

/// Opens the system file picker and returns the file's text, or null when the
/// user cancels. Throws when the file cannot be read.
///
/// iOS Safari needs the <input> to be attached to the page (a detached one can
/// be garbage-collected before "change" fires) and is unreliable with an
/// `accept` filter on .json files, so none is set.
Future<String?> pickTextFile() {
  final c = Completer<String?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..style.display = 'none';
  web.document.body!.append(input);

  void finish(String? v, [Object? error]) {
    if (c.isCompleted) return;
    input.remove();
    if (error != null) {
      c.completeError(error);
    } else {
      c.complete(v);
    }
  }

  Future<void> readFile() async {
    final f = input.files?.item(0);
    if (f == null) {
      finish(null);
      return;
    }
    try {
      final text = (await f.text().toDart).toDart;
      finish(text);
    } catch (e) {
      finish(null, e);
    }
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      readFile();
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
