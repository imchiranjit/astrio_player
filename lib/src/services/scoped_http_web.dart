import 'dart:js_interop';
import 'dart:typed_data';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url, _RequestInit options);

extension type _RequestInit._(JSObject _) implements JSObject {
  external factory _RequestInit({
    JSObject headers,
    String redirect,
    JSObject signal,
  });
}

@JS('AbortSignal')
extension type _AbortSignal._(JSObject _) implements JSObject {
  external static _AbortSignal timeout(int milliseconds);
}

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<Uint8List> fetchWithoutRedirect(
  Uri uri,
  Map<String, String> headers,
) async {
  final response = await _fetch(
    uri.toString().toJS,
    _RequestInit(
      headers: headers.jsify() as JSObject,
      redirect: 'error',
      signal: _AbortSignal.timeout(10000),
    ),
  ).toDart;
  if (!response.ok) throw StateError('HTTP request failed');
  return (await response.arrayBuffer().toDart).toDart.asUint8List();
}
