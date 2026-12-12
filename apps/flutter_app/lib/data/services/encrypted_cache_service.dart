import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'cache_storage_stub.dart';

class CachedDocumentEntry {
  const CachedDocumentEntry({
    required this.materialId,
    required this.title,
    required this.sha256,
    required this.sizeBytes,
    required this.lastAccessedMs,
    this.courseCode,
    this.pinned = false,
  });

  final String materialId;
  final String title;
  final String? courseCode;
  final String sha256;
  final int sizeBytes;
  final int lastAccessedMs;
  final bool pinned;

  CachedDocumentEntry copyWith({
    int? lastAccessedMs,
    bool? pinned,
  }) {
    return CachedDocumentEntry(
      materialId: materialId,
      title: title,
      courseCode: courseCode,
      sha256: sha256,
      sizeBytes: sizeBytes,
      lastAccessedMs: lastAccessedMs ?? this.lastAccessedMs,
      pinned: pinned ?? this.pinned,
    );
  }

  Map<String, dynamic> toMap() => {
        'materialId': materialId,
        'title': title,
        'courseCode': courseCode,
        'sha256': sha256,
        'sizeBytes': sizeBytes,
        'lastAccessedMs': lastAccessedMs,
        'pinned': pinned,
      };

  factory CachedDocumentEntry.fromMap(Map<String, dynamic> map) {
    return CachedDocumentEntry(
      materialId: (map['materialId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      courseCode: map['courseCode'] as String?,
      sha256: (map['sha256'] as String?) ?? '',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      lastAccessedMs: (map['lastAccessedMs'] as num?)?.toInt() ?? 0,
      pinned: (map['pinned'] as bool?) ?? false,
    );
  }
}

/// Encrypted LRU + offline-pin document cache over OPFS/IndexedDB (Web)
/// and AppSupportDirectory (Mobile/Desktop).
class EncryptedCacheService {
  EncryptedCacheService({
    CacheStorageAdapter? storage,
    int? maxBytes,
  })  : _storage = storage ?? PlatformCacheStorage(),
        _maxBytes = maxBytes ?? AppConfig.defaultCacheQuotaMb * 1024 * 1024;

  static const _indexPrefKey = 'lpu_cache_index_v1';
  static const _keyPrefKey = 'lpu_cache_aes_key_v1';
  static const _nonceLength = 12;
  static const _macLength = 16;

  final CacheStorageAdapter _storage;
  final AesGcm _aesGcm = AesGcm.with256bits();
  int _maxBytes;

  int get maxBytes => _maxBytes;
  set maxBytes(int bytes) => _maxBytes = bytes;

  Future<SecretKey> _getOrCreateKey(SharedPreferences prefs) async {
    final existing = prefs.getString(_keyPrefKey);
    if (existing != null && existing.isNotEmpty) {
      return SecretKey(base64Decode(existing));
    }
    final generated = await _aesGcm.newSecretKey();
    final raw = await generated.extractBytes();
    await prefs.setString(_keyPrefKey, base64Encode(raw));
    return SecretKey(raw);
  }

  Future<Map<String, CachedDocumentEntry>> _loadIndex(
    SharedPreferences prefs,
  ) async {
    final raw = prefs.getString(_indexPrefKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = <String, CachedDocumentEntry>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          map[entry.key] = CachedDocumentEntry.fromMap(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveIndex(
    SharedPreferences prefs,
    Map<String, CachedDocumentEntry> index,
  ) async {
    final encoded = <String, dynamic>{};
    for (final entry in index.entries) {
      encoded[entry.key] = entry.value.toMap();
    }
    await prefs.setString(_indexPrefKey, jsonEncode(encoded));
  }

  Future<List<CachedDocumentEntry>> listEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final entries = index.values.toList()
      ..sort((a, b) => b.lastAccessedMs.compareTo(a.lastAccessedMs));
    return entries;
  }

  Future<int> totalCachedBytes() async {
    final entries = await listEntries();
    return entries.fold<int>(0, (sum, e) => sum + e.sizeBytes);
  }

  Future<bool> isCached(String materialId, String expectedSha256) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final entry = index[materialId];
    return entry != null &&
        (expectedSha256.isEmpty || entry.sha256 == expectedSha256);
  }

  Future<Uint8List?> getDecryptedPdf({
    required String materialId,
    required String expectedSha256,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final entry = index[materialId];
    if (entry == null) return null;

    if (expectedSha256.isNotEmpty && entry.sha256 != expectedSha256) {
      // Stale version detected -> remove old encrypted blob
      await _storage.deleteBytes(materialId);
      index.remove(materialId);
      await _saveIndex(prefs, index);
      return null;
    }

    final packed = await _storage.readBytes(materialId);
    if (packed == null || packed.length <= _nonceLength + _macLength) {
      index.remove(materialId);
      await _saveIndex(prefs, index);
      return null;
    }

    try {
      final secretKey = await _getOrCreateKey(prefs);
      final box = SecretBox.fromConcatenation(
        packed,
        nonceLength: _nonceLength,
        macLength: _macLength,
      );
      final plain = await _aesGcm.decrypt(box, secretKey: secretKey);

      index[materialId] = entry.copyWith(
        lastAccessedMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _saveIndex(prefs, index);

      return Uint8List.fromList(plain);
    } catch (_) {
      await _storage.deleteBytes(materialId);
      index.remove(materialId);
      await _saveIndex(prefs, index);
      return null;
    }
  }

  Future<void> putEncryptedPdf({
    required String materialId,
    required String title,
    required String sha256,
    required Uint8List plainPdfBytes,
    String? courseCode,
    bool pinned = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final secretKey = await _getOrCreateKey(prefs);
    final box = await _aesGcm.encrypt(
      plainPdfBytes,
      secretKey: secretKey,
      nonce: _aesGcm.newNonce(),
    );
    final packed = box.concatenation();

    final index = await _loadIndex(prefs);
    final wasPinned = index[materialId]?.pinned ?? pinned;

    await _evictIfNeeded(
      index,
      incomingBytes: packed.length,
      excludingId: materialId,
    );

    final wrote = await _storage.writeBytes(materialId, packed);
    if (!wrote) return;

    index[materialId] = CachedDocumentEntry(
      materialId: materialId,
      title: title,
      courseCode: courseCode,
      sha256: sha256,
      sizeBytes: packed.length,
      lastAccessedMs: DateTime.now().millisecondsSinceEpoch,
      pinned: wasPinned,
    );
    await _saveIndex(prefs, index);
  }

  Future<void> setPinned(String materialId, bool pinned) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final entry = index[materialId];
    if (entry == null) return;
    index[materialId] = entry.copyWith(pinned: pinned);
    await _saveIndex(prefs, index);
  }

  Future<void> removeEntry(String materialId) async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    index.remove(materialId);
    await _storage.deleteBytes(materialId);
    await _saveIndex(prefs, index);
  }

  Future<void> clearUnpinned() async {
    final prefs = await SharedPreferences.getInstance();
    final index = await _loadIndex(prefs);
    final toRemove = index.values.where((e) => !e.pinned).map((e) => e.materialId).toList();
    for (final id in toRemove) {
      index.remove(id);
      await _storage.deleteBytes(id);
    }
    await _saveIndex(prefs, index);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await _storage.clearAll();
    await prefs.remove(_indexPrefKey);
  }

  Future<void> _evictIfNeeded(
    Map<String, CachedDocumentEntry> index, {
    required int incomingBytes,
    required String excludingId,
  }) async {
    int total = 0;
    for (final e in index.values) {
      if (e.materialId != excludingId) {
        total += e.sizeBytes;
      }
    }
    if (total + incomingBytes <= _maxBytes) return;

    final evictable = index.values
        .where((e) => !e.pinned && e.materialId != excludingId)
        .toList()
      ..sort((a, b) => a.lastAccessedMs.compareTo(b.lastAccessedMs));

    for (final victim in evictable) {
      if (total + incomingBytes <= _maxBytes) break;
      await _storage.deleteBytes(victim.materialId);
      index.remove(victim.materialId);
      total -= victim.sizeBytes;
    }
  }
}
