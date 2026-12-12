import 'dart:typed_data';

abstract class CacheStorageAdapter {
  Future<bool> writeBytes(String key, Uint8List bytes);
  Future<Uint8List?> readBytes(String key);
  Future<bool> deleteBytes(String key);
  Future<bool> clearAll();
}
