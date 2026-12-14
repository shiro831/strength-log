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

Future<String?> pickTextFile() {
  final c = Completer<String?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = '.json,application/json,text/plain';
  Future<void> readFile() async {
    final f = input.files?.item(0);
    if (f == null) {
      if (!c.isCompleted) c.complete(null);
      return;
    }
    try {
      final text = (await f.text().toDart).toDart;
      if (!c.isCompleted) c.complete(text);
    } catch (_) {
      if (!c.isCompleted) c.complete(null);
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
      if (!c.isCompleted) c.complete(null);
    }).toJS,
  );
  input.click();
  return c.future;
}
