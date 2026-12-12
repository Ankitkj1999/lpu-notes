import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/services/cache_storage_adapter.dart';
import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryCacheStorage implements CacheStorageAdapter {
  final Map<String, Uint8List> store = {};

  @override
  Future<bool> clearAll() async {
    store.clear();
    return true;
  }

  @override
  Future<bool> deleteBytes(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<Uint8List?> readBytes(String key) async => store[key];

  @override
  Future<bool> writeBytes(String key, Uint8List bytes) async {
    store[key] = bytes;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EncryptedCacheService', () {
    late _InMemoryCacheStorage storage;
    late EncryptedCacheService cache;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      storage = _InMemoryCacheStorage();
      cache = EncryptedCacheService(storage: storage, maxBytes: 1500);
    });

    test('encrypts payload at rest and returns exact decrypted PDF on hit', () async {
      final plain = Uint8List.fromList(utf8.encode('%PDF-1.7\nLPU Notes Secret Bytes'));
      await cache.putEncryptedPdf(
        materialId: 'm1',
        title: 'Unit 1 Notes',
        sha256: 'hash_v1',
        plainPdfBytes: plain,
      );

      // Stored bytes must not match plaintext
      final stored = storage.store['m1'];
      expect(stored, isNotNull);
      expect(stored, isNot(equals(plain)));

      // Matching sha256 hits cache cleanly
      final decrypted = await cache.getDecryptedPdf(
        materialId: 'm1',
        expectedSha256: 'hash_v1',
      );
      expect(decrypted, equals(plain));
    });

    test('invalidates cache when sha256 version changes', () async {
      final plain = Uint8List.fromList(utf8.encode('%PDF-1.7\nOld Version'));
      await cache.putEncryptedPdf(
        materialId: 'm2',
        title: 'Syllabus',
        sha256: 'old_sha',
        plainPdfBytes: plain,
      );

      final miss = await cache.getDecryptedPdf(
        materialId: 'm2',
        expectedSha256: 'new_sha',
      );
      expect(miss, isNull);
      expect(storage.store.containsKey('m2'), isFalse);
    });

    test('evicts oldest unpinned entries under quota while preserving pinned', () async {
      final payload = Uint8List.fromList(List<int>.filled(600, 65));

      await cache.putEncryptedPdf(
        materialId: 'pinned_doc',
        title: 'Pinned Exam Notes',
        sha256: 's1',
        plainPdfBytes: payload,
        pinned: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await cache.putEncryptedPdf(
        materialId: 'unpinned_old',
        title: 'Old Unpinned',
        sha256: 's2',
        plainPdfBytes: payload,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      // Adding 3rd 600+ byte doc exceeds 1500-byte quota -> must evict unpinned_old
      await cache.putEncryptedPdf(
        materialId: 'unpinned_new',
        title: 'New Unpinned',
        sha256: 's3',
        plainPdfBytes: payload,
      );

      expect(await cache.isCached('pinned_doc', 's1'), isTrue);
      expect(await cache.isCached('unpinned_old', 's2'), isFalse);
      expect(await cache.isCached('unpinned_new', 's3'), isTrue);
    });
  });
}
