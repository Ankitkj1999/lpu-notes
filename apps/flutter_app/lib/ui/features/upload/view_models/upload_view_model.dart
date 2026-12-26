import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/pdf_optimizer_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';

class UploadViewModel extends ChangeNotifier {
  UploadViewModel({
    required CatalogRepository catalogRepo,
    required MaterialRepository materialRepo,
    required AuthRepository authRepo,
    String? initialCourseCode,
    StudyMaterialType? initialType,
    PdfOptimizerService? optimizer,
  })  : _catalogRepo = catalogRepo,
        _materialRepo = materialRepo,
        _authRepo = authRepo,
        _optimizer = optimizer ?? PdfOptimizerService(),
        _courseCode = (initialCourseCode ?? '').trim().toUpperCase(),
        _type = initialType ?? StudyMaterialType.notes;

  static const allowedExtensions = [
    'pdf',
    'ppt',
    'pptx',
    'doc',
    'docx',
    'txt',
    'md',
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

  final CatalogRepository _catalogRepo;
  final MaterialRepository _materialRepo;
  final AuthRepository _authRepo;
  final PdfOptimizerService _optimizer;

  String _courseCode;
  String get courseCode => _courseCode;

  StudyMaterialType _type;
  StudyMaterialType get type => _type;

  bool _optimizeScan = true;
  bool get optimizeScan => _optimizeScan;

  bool _grayscale = false;
  bool get grayscale => _grayscale;

  bool _bundleImagesAsPdf = true;
  bool get bundleImagesAsPdf => _bundleImagesAsPdf;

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

  String? _suggestedTitle;
  String? get suggestedTitle => _suggestedTitle;

  Uint8List? _preparedBytes;
  Uint8List? get preparedBytes => _preparedBytes;

  String _preparedSha256 = '';
  String _fileExt = 'pdf';
  String get fileExt => _fileExt;

  String _mimeType = 'application/pdf';
  String get mimeType => _mimeType;

  MaterialFormat _format = MaterialFormat.pdf;
  MaterialFormat get format => _format;

  int _originalBytes = 0;
  int get originalBytes => _originalBytes;

  int get preparedSizeBytes => _preparedBytes?.length ?? 0;

  int _pageCount = 1;
  int get pageCount => _pageCount;

  Uint8List? _thumbnailJpeg;

  double get savedRatio => _originalBytes <= 0
      ? 0
      : (_originalBytes - preparedSizeBytes) / _originalBytes;

  PdfInspectionResult? _inspection;
  PdfInspectionResult? get inspection => _inspection;

  Uint8List? _rawPdfSource;
  List<Uint8List>? _rawImagesSource;
  String? _singleImageExt;

  bool get isPdfMode => _format == MaterialFormat.pdf && _rawPdfSource != null;
  bool get hasImagesSource =>
      _rawImagesSource != null && _rawImagesSource!.isNotEmpty;

  void setCourseCode(String raw) {
    _courseCode = raw.trim().toUpperCase();
    _duplicateTitle = null;
    notifyListeners();
    _checkDuplicateIfReady();
  }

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

  Future<void> setBundleImagesAsPdf(bool value) async {
    _bundleImagesAsPdf = value;
    await _reprocess();
  }

  Future<void> pickAnyDocument() async {
    _error = null;
    _duplicateTitle = null;
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    if (bytes.isEmpty) {
      _error = 'Could not read selected file bytes.';
      notifyListeners();
      return;
    }

    final ext = _extractExt(picked.name);
    _sourceName = picked.name;
    _suggestedTitle = _cleanTitleFromFilename(picked.name);
    _rawImagesSource = null;
    _rawPdfSource = null;
    _inspection = null;
    _thumbnailJpeg = null;

    if (ext == 'pdf') {
      _rawPdfSource = bytes;
      await _reprocess();
      return;
    }

    if (ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp') {
      _rawImagesSource = [bytes];
      _singleImageExt = ext == 'jpeg' ? 'jpg' : ext;
      _bundleImagesAsPdf = false;
      await _reprocess();
      return;
    }

    // Office docs (ppt/pptx/doc/docx) or text/markdown
    _originalBytes = bytes.length;
    if (bytes.length > AppConfig.maxUploadPdfBytes) {
      _preparedBytes = null;
      _error =
          'File is ${(bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB. Max allowed is 25 MB.';
      notifyListeners();
      return;
    }
    _fileExt = ext;
    _format = MaterialFormat.fromFileExt(ext);
    _mimeType = MaterialFormat.mimeTypeForExt(ext);
    _preparedBytes = bytes;
    _preparedSha256 = PdfOptimizerService.computeSha256(bytes);
    _pageCount = _format == MaterialFormat.text ? 1 : 0;
    if (ext == 'ppt' || ext == 'pptx') {
      _type = StudyMaterialType.ppt;
    }
    notifyListeners();
    await _checkDuplicateIfReady();
  }

  Future<void> pickNoteImages() async {
    _error = null;
    _duplicateTitle = null;
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;

    final images = <Uint8List>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      if (bytes.isNotEmpty) images.add(bytes);
    }
    if (images.isEmpty) return;

    _rawPdfSource = null;
    _rawImagesSource = images;
    _singleImageExt = _extractExt(files.first.name);
    if (_singleImageExt == 'jpeg') _singleImageExt = 'jpg';
    _bundleImagesAsPdf = images.length > 1;
    _sourceName = images.length == 1
        ? files.first.name
        : '${images.length} handwritten / scanned image(s)';
    _suggestedTitle = images.length == 1
        ? _cleanTitleFromFilename(files.first.name)
        : 'Handwritten Notes (${images.length} pages)';
    await _reprocess();
  }

  Future<void> _reprocess() async {
    _isProcessing = true;
    _error = null;
    _duplicateTitle = null;
    notifyListeners();

    try {
      if (_rawImagesSource != null && _rawImagesSource!.isNotEmpty) {
        if (_bundleImagesAsPdf || _rawImagesSource!.length > 1) {
          final res = await _optimizer.buildPdfFromImages(
            _rawImagesSource!,
            grayscale: _grayscale,
          );
          _preparedBytes = res.bytes;
          _originalBytes = res.originalBytes;
          _preparedSha256 = res.sha256Hex;
          _pageCount = res.pageCount;
          _thumbnailJpeg = res.thumbnailJpeg;
          _format = MaterialFormat.pdf;
          _fileExt = 'pdf';
          _mimeType = 'application/pdf';
        } else {
          final raw = _rawImagesSource!.first;
          final ext = _singleImageExt ?? 'jpg';
          _preparedBytes = raw;
          _originalBytes = raw.length;
          _preparedSha256 = PdfOptimizerService.computeSha256(raw);
          _pageCount = 1;
          _thumbnailJpeg = null;
          _format = MaterialFormat.image;
          _fileExt = ext;
          _mimeType = MaterialFormat.mimeTypeForExt(ext);
        }
      } else if (_rawPdfSource != null) {
        final inspect = await _optimizer.inspectPdf(_rawPdfSource!);
        _inspection = inspect;
        if (!inspect.isPdfHeaderValid) {
          _preparedBytes = null;
          _error = 'Selected file is not a valid PDF document.';
          return;
        }
        final runScanOpt =
            _optimizeScan && inspect.shouldRecommendScanOptimization;
        final res = await _optimizer.optimizePdf(
          _rawPdfSource!,
          downsampleScans: runScanOpt,
          grayscale: _grayscale,
        );
        _preparedBytes = res.bytes;
        _originalBytes = res.originalBytes;
        _preparedSha256 = res.sha256Hex;
        _pageCount = res.pageCount;
        _thumbnailJpeg = res.thumbnailJpeg;
        _format = MaterialFormat.pdf;
        _fileExt = 'pdf';
        _mimeType = 'application/pdf';
      }

      if (_preparedBytes != null &&
          _preparedBytes!.length > AppConfig.maxUploadPdfBytes) {
        _error =
            'Prepared file is ${(_preparedBytes!.length / (1024 * 1024)).toStringAsFixed(1)} MB. Max allowed is 25 MB.';
        return;
      }
      await _checkDuplicateIfReady();
    } catch (e) {
      _error = 'Failed to prepare document: $e';
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  Future<void> _checkDuplicateIfReady() async {
    if (_preparedBytes == null ||
        _preparedSha256.isEmpty ||
        _courseCode.isEmpty) {
      return;
    }
    try {
      final dup = await _materialRepo.findDuplicate(
        courseCode: _courseCode,
        sha256Hex: _preparedSha256,
      );
      _duplicateTitle = dup?.title;
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> submit({
    required String title,
    String? description,
    String? term,
    String? folderInput,
  }) async {
    final bytes = _preparedBytes;
    final user = _authRepo.user;
    if (bytes == null || _courseCode.isEmpty || user.isGuest) return false;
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

      final parsedFolder = MaterialItem.parseFolderInput(folderInput);
      await _materialRepo.submitUpload(
        courseCode: _courseCode,
        title: title,
        description: description,
        term: term,
        folder: parsedFolder.folder,
        unit: parsedFolder.unit,
        unitTitle: parsedFolder.unitTitle,
        type: _type,
        fileBytes: bytes,
        fileExt: _fileExt,
        mimeType: _mimeType,
        format: _format,
        pageCount: _pageCount,
        originalFileName: _sourceName,
        uploaderUid: user.uid,
        uploaderName: user.displayName,
        uploaderIsLpuVerified: user.isLpuVerified,
        idToken: idToken,
        thumbnailJpeg: _thumbnailJpeg,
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

  List<String> matchingCourseSuggestions(String input) {
    return _catalogRepo
        .searchCourses(input, limit: 8)
        .map((c) => c.code)
        .toList();
  }

  static String _extractExt(String name) {
    final idx = name.lastIndexOf('.');
    if (idx < 0 || idx == name.length - 1) return 'pdf';
    return name.substring(idx + 1).toLowerCase();
  }

  static String _cleanTitleFromFilename(String name) {
    final withoutExt = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return withoutExt.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  }
}
