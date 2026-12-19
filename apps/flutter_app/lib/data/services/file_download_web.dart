import 'dart:js_interop';
import 'dart:typed_data';

@JS('lpuCacheBridge')
external _LpuDownloadBridge? get _bridge;

extension type _LpuDownloadBridge(JSObject _) implements JSObject {
  external JSBoolean downloadBytes(
    JSString filename,
    JSString mimeType,
    JSUint8Array bytes,
  );
}

/// Triggers a browser download on Flutter Web via blob URL.
Future<String?> saveOrDownloadFile({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  final bridge = _bridge;
  if (bridge == null) return null;
  final ok = bridge.downloadBytes(filename.toJS, mimeType.toJS, bytes.toJS);
  return ok.toDart ? filename : null;
}
