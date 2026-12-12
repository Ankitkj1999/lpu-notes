import 'dart:js_interop';
import 'dart:typed_data';

import 'cache_storage_adapter.dart';

@JS('lpuCacheBridge')
external _LpuCacheBridge? get _bridge;

extension type _LpuCacheBridge(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> writeBytes(JSString key, JSUint8Array bytes);
  external JSPromise<JSUint8Array?> readBytes(JSString key);
  external JSPromise<JSBoolean> deleteBytes(JSString key);
  external JSPromise<JSBoolean> clearAll();
}

class PlatformCacheStorage implements CacheStorageAdapter {
  @override
  Future<bool> writeBytes(String key, Uint8List bytes) async {
    final bridge = _bridge;
    if (bridge == null) return false;
    final res = await bridge.writeBytes(key.toJS, bytes.toJS).toDart;
    return res.toDart;
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    final bridge = _bridge;
    if (bridge == null) return null;
    final res = await bridge.readBytes(key.toJS).toDart;
    return res?.toDart;
  }

  @override
  Future<bool> deleteBytes(String key) async {
    final bridge = _bridge;
    if (bridge == null) return false;
    final res = await bridge.deleteBytes(key.toJS).toDart;
    return res.toDart;
  }

  @override
  Future<bool> clearAll() async {
    final bridge = _bridge;
    if (bridge == null) return false;
    final res = await bridge.clearAll().toDart;
    return res.toDart;
  }
}
