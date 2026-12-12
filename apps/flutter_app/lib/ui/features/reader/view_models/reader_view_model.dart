import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:lpu_notes/ui/data/repositories/auth_repository.dart';
import 'package:lpu_notes/ui/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/domain/models/material_item.dart';

class ReaderViewModel extends ChangeNotifier {
  ReaderViewModel({
    required this.materialId,
    required MaterialRepository materialRepo,
    required AuthRepository authRepo,
    MaterialItem? initialItem,
  })  : _materialRepo = materialRepo,
        _authRepo = authRepo,
        _item = initialItem;

  final String materialId;
  final MaterialRepository _materialRepo;
  final AuthRepository _authRepo;

  MaterialItem? _item;
  MaterialItem? get item => _item;

  Uint8List? _pdfBytes;
  Uint8List? get pdfBytes => _pdfBytes;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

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
      _pdfBytes = await _materialRepo.loadPdfBytes(
        target,
        idToken: idToken,
        pinOffline: _isPinnedOffline,
      );
    } catch (e) {
      _error = 'Unable to load document: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> togglePinOffline() async {
    final target = _item;
    if (target == null) return;
    _isPinnedOffline = !_isPinnedOffline;
    notifyListeners();
    await _materialRepo.cacheService.setPinned(target.id, _isPinnedOffline);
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
