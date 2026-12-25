import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/analytics_service.dart';
import 'package:lpu_notes/data/services/file_download_stub.dart';
import 'package:lpu_notes/domain/models/material_item.dart';

class ReaderViewModel extends ChangeNotifier {
  ReaderViewModel({
    required this.materialId,
    required MaterialRepository materialRepo,
    required AuthRepository authRepo,
    AnalyticsService? analyticsService,
    MaterialItem? initialItem,
  })  : _materialRepo = materialRepo,
        _authRepo = authRepo,
        _analytics = analyticsService,
        _item = initialItem;

  final String materialId;
  final MaterialRepository _materialRepo;
  final AuthRepository _authRepo;
  final AnalyticsService? _analytics;

  MaterialItem? _item;
  MaterialItem? get item => _item;

  Uint8List? _bytes;
  Uint8List? get bytes => _bytes;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _isDownloading = false;
  bool get isDownloading => _isDownloading;

  String? _error;
  String? get error => _error;

  bool _isPinnedOffline = false;
  bool get isPinnedOffline => _isPinnedOffline;

  bool _invertColors = false;
  bool get invertColors => _invertColors;

  Future<void> loadDocument() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _item ??= await _materialRepo.getMaterialById(materialId);
      final target = _item;
      if (target == null) {
        _error = 'Document not found or you do not have access.';
        return;
      }

      final entries = await _materialRepo.cacheService.listEntries();
      for (final e in entries) {
        if (e.materialId == target.id) {
          _isPinnedOffline = e.pinned;
          break;
        }
      }

      final idToken = await _authRepo.getIdToken();
      try {
        _bytes = await _materialRepo.loadMaterialBytes(
          target,
          idToken: idToken,
          pinOffline: _isPinnedOffline,
        );
      } catch (firstErr) {
        final refreshed = await _authRepo.getIdToken(forceRefresh: true);
        if (refreshed == null || refreshed.isEmpty || refreshed == idToken) {
          rethrow;
        }
        _bytes = await _materialRepo.loadMaterialBytes(
          target,
          idToken: refreshed,
          pinOffline: _isPinnedOffline,
        );
      }
      unawaited(_analytics?.logMaterialOpened(target));
    } catch (e) {
      _error = 'Unable to load document: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> downloadCurrentFile() async {
    final target = _item;
    final data = _bytes;
    if (target == null) return null;
    _isDownloading = true;
    notifyListeners();
    try {
      final fileBytes = data ??
          await _materialRepo.loadMaterialBytes(
            target,
            idToken: await _authRepo.getIdToken(),
            asAttachment: true,
          );
      final savedName = await saveOrDownloadFile(
        filename: target.downloadFileName,
        mimeType: target.mimeType,
        bytes: fileBytes,
      );
      if (savedName != null) {
        unawaited(_analytics?.logMaterialDownloaded(target));
      }
      return savedName;
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  Future<bool> openCurrentInNewTab() async {
    final target = _item;
    final data = _bytes;
    if (target == null || data == null) return false;
    return openBytesInNewTab(
      mimeType: target.mimeType,
      bytes: data,
    );
  }

  Future<void> togglePinOffline() async {
    final target = _item;
    if (target == null) return;
    _isPinnedOffline = !_isPinnedOffline;
    notifyListeners();
    await _materialRepo.cacheService.setPinned(target.id, _isPinnedOffline);
    unawaited(_analytics?.logMaterialPinned(target, pinned: _isPinnedOffline));
  }

  void toggleNightInvert() {
    _invertColors = !_invertColors;
    notifyListeners();
  }

  Future<void> reportDocument({
    required String reason,
    required String details,
  }) async {
    final user = _authRepo.user;
    if (user.isGuest || _item == null) return;
    await _materialRepo.submitReport(
      materialId: _item!.id,
      reason: reason,
      details: details,
      reporterUid: user.uid,
    );
  }
}
