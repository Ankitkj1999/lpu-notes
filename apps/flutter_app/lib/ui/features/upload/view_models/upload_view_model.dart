import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'package:lpu_notes/ui/config/app_config.dart';
import 'package:lpu_notes/ui/data/repositories/auth_repository.dart';
import 'package:lpu_notes/ui/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/ui/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/data/services/pdf_optimizer_service.dart';
import 'package:lpu_notes/ui/domain/models/academic_node.dart';
import 'package:lpu_notes/ui/domain/models/material_item.dart';

class UploadViewModel extends ChangeNotifier {
  UploadViewModel({
    required this.targetNodeId,
    required CatalogRepository catalogRepo,
    required MaterialRepository materialRepo,
    required AuthRepository authRepo,
    PdfOptimizerService? optimizer,
  })  : _catalogRepo = catalogRepo,
        _materialRepo = materialRepo,
        _authRepo = authRepo,
        _optimizer = optimizer ?? PdfOptimizerService();

  final String targetNodeId;
  final CatalogRepository _catalogRepo;
  final MaterialRepository _materialRepo;
  final AuthRepository _authRepo;
  final PdfOptimizerService _optimizer;

  AcademicNode? get targetNode =>
      _catalogRepo.resolveEffectiveNode(_catalogRepo.getNode(targetNodeId));

  StudyMaterialType _type = StudyMaterialType.notes;
  StudyMaterialType get type => _type;

  bool _optimizeScan = true;
  bool get optimizeScan => _optimizeScan;

  bool _grayscale = false;
  bool get grayscale => _grayscale;

  bool _isProcessing = false;
  bool get isProcessing => _isProcessing;

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  String? _error;
  String? get error => _error;

  String? _duplicateTitle;
  String? get duplicateTitle => _duplicateTitle;

  String? _sourceName;
  String? get sourceName => _sourceName;

  PdfInspectionResult? _inspection;
  PdfInspectionResult? get inspection => _inspection;

  PdfOptimizationResult? _prepared;
  PdfOptimizationResult? get prepared => _prepared;

  Uint8List? _rawPdfSource;
  List<Uint8List>? _rawImagesSource;

  void setType(StudyMaterialType t) {
    _type = t;
    notifyListeners();
  }

  Future<void> setOptimizeScan(bool value) async {
    _optimizeScan = value;
    await _reprocess();
  }

  Future<void> setGrayscale(bool value) async {
    _grayscale = value;
    await _reprocess();
  }

  Future<void> pickPdfFile() async {
    _error = null;
    _duplicateTitle = null;
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      _error = 'Could not read selected file bytes.';
      notifyListeners();
      return;
    }

    _rawImagesSource = null;
    _rawPdfSource = bytes;
    _sourceName = picked.name;
    await _reprocess();
  }

  Future<void> pickNoteImages() async {
    _error = null;
    _duplicateTitle = null;
    final files = await FilePicker.pickFiles(
      type: FileType.image,
    );
    if (files.isEmpty) return;

    final images = <Uint8List>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      if (bytes.isNotEmpty) images.add(bytes);
    }
    if (images.isEmpty) return;

    _rawPdfSource = null;
    _rawImagesSource = images;
    _sourceName = '${images.length} scanned image(s)';
    await _reprocess();
  }

  Future<void> _reprocess() async {
    _isProcessing = true;
    _error = null;
    _duplicateTitle = null;
    notifyListeners();

    try {
      if (_rawImagesSource != null) {
        _inspection = null;
        _prepared = await _optimizer.buildPdfFromImages(
          _rawImagesSource!,
          grayscale: _grayscale,
        );
      } else if (_rawPdfSource != null) {
        final inspect = await _optimizer.inspectPdf(_rawPdfSource!);
        _inspection = inspect;
        if (!inspect.isPdfHeaderValid) {
          _prepared = null;
          _error = 'Selected file is not a valid PDF document.';
          return;
        }
        final runScanOpt =
            _optimizeScan && inspect.shouldRecommendScanOptimization;
        _prepared = await _optimizer.optimizePdf(
          _rawPdfSource!,
          downsampleScans: runScanOpt,
          grayscale: _grayscale,
        );
      }

      final ready = _prepared;
      final node = targetNode;
      if (ready != null && node != null) {
        if (ready.optimizedBytes > AppConfig.maxUploadPdfBytes) {
          _error =
              'Optimized PDF is ${(ready.optimizedBytes / (1024 * 1024)).toStringAsFixed(1)} MB. Max allowed is 25 MB.';
          return;
        }
        final dup = await _materialRepo.findDuplicate(
          effectiveNodeId: node.id,
          sha256Hex: ready.sha256Hex,
        );
        if (dup != null) {
          _duplicateTitle = dup.title;
        }
      }
    } catch (e) {
      _error = 'Failed to prepare document: $e';
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Future<bool> submit({
    required String title,
    String? description,
  }) async {
    final ready = _prepared;
    final node = targetNode;
    final user = _authRepo.user;
    if (ready == null || node == null || user.isGuest) return false;
    if (_duplicateTitle != null) return false;

    if (!AppConfig.isFirebaseConfigured || !AppConfig.isWorkerConfigured) {
      _error =
          'Live upload requires Firebase and Cloudflare Worker config (--dart-define).';
      notifyListeners();
      return false;
    }

    _isUploading = true;
    _error = null;
    notifyListeners();
    try {
      final idToken = await _authRepo.getIdToken(forceRefresh: true);
      if (idToken == null || idToken.isEmpty) {
        _error = 'Please sign in again to upload.';
        return false;
      }

      await _materialRepo.submitUpload(
        effectiveNodeId: node.id,
        courseCode: node.code,
        title: title,
        description: description,
        type: _type,
        pdfBytes: ready.bytes,
        pageCount: ready.pageCount,
        uploaderUid: user.uid,
        uploaderName: user.displayName,
        uploaderIsLpuVerified: user.isLpuVerified,
        idToken: idToken,
        thumbnailJpeg: ready.thumbnailJpeg,
      );
      return true;
    } catch (e) {
      _error = 'Upload failed: $e';
      return false;
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }
}
