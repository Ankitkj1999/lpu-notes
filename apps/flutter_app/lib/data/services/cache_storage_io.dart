import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'cache_storage_adapter.dart';

class PlatformCacheStorage implements CacheStorageAdapter {
  Future<Directory> _getCacheDir() async {
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory('${supportDir.path}/lpu_notes_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _sanitize(String key) => key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  @override
  Future<bool> writeBytes(String key, Uint8List bytes) async {
    final dir = await _getCacheDir();
    final file = File('${dir.path}/${_sanitize(key)}.enc');
    await file.writeAsBytes(bytes, flush: true);
    return true;
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    final dir = await _getCacheDir();
    final file = File('${dir.path}/${_sanitize(key)}.enc');
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<bool> deleteBytes(String key) async {
    final dir = await _getCacheDir();
    final file = File('${dir.path}/${_sanitize(key)}.enc');
    if (await file.exists()) {
      await file.delete();
    }
    return true;
  }

  @override
  Future<bool> clearAll() async {
    final dir = await _getCacheDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    return true;
  }
}
