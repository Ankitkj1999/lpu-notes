import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' hide PdfDocument;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

class PdfInspectionResult {
  const PdfInspectionResult({
    required this.pageCount,
    required this.originalBytes,
    required this.sha256Hex,
    required this.isLikelyScanned,
    required this.isPdfHeaderValid,
    this.bytesPerPage = 0,
  });

  final int pageCount;
  final int originalBytes;
  final String sha256Hex;
  final bool isLikelyScanned;
  final bool isPdfHeaderValid;
  final int bytesPerPage;

  /// Suggest scan optimization when file averages > 350 KB per page and lacks dense text.
  bool get shouldRecommendScanOptimization =>
      isLikelyScanned && bytesPerPage > 350 * 1024;
}

class PdfOptimizationResult {
  const PdfOptimizationResult({
    required this.bytes,
    required this.sha256Hex,
    required this.pageCount,
    required this.originalBytes,
    required this.optimizedBytes,
    required this.wasRecompressed,
    this.thumbnailJpeg,
  });

  final Uint8List bytes;
  final String sha256Hex;
  final int pageCount;
  final int originalBytes;
  final int optimizedBytes;
  final bool wasRecompressed;
  final Uint8List? thumbnailJpeg;

  double get savedRatio => originalBytes <= 0
      ? 0
      : (originalBytes - optimizedBytes) / originalBytes;
}

class PdfOptimizerService {
  static bool hasPdfMagicHeader(Uint8List bytes) {
    if (bytes.length < 5) return false;
    return bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46 && // F
        bytes[4] == 0x2d; // -
  }

  static String computeSha256(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Inspects PDF structure, page count, and text density using pdfrx so
  /// digital vector PDFs are never needlessly rasterized.
  Future<PdfInspectionResult> inspectPdf(Uint8List bytes) async {
    final validHeader = hasPdfMagicHeader(bytes);
    final hash = computeSha256(bytes);
    if (!validHeader) {
      return PdfInspectionResult(
        pageCount: 0,
        originalBytes: bytes.length,
        sha256Hex: hash,
        isLikelyScanned: false,
        isPdfHeaderValid: false,
      );
    }

    final doc = await PdfDocument.openData(
      bytes,
      sourceName: 'inspect_${hash.substring(0, 8)}.pdf',
    );
    try {
      final count = doc.pages.length;
      if (count == 0) {
        return PdfInspectionResult(
          pageCount: 0,
          originalBytes: bytes.length,
          sha256Hex: hash,
          isLikelyScanned: false,
          isPdfHeaderValid: false,
        );
      }

      int textLen = 0;
      final samplePages = count < 3 ? count : 3;
      for (int i = 0; i < samplePages; i++) {
        final pageText =
            await doc.pages[i].loadStructuredText(ensureLoaded: true);
        textLen += pageText.fullText.trim().length;
      }

      final perPage = bytes.length ~/ count;
      final likelyScan = textLen < 120;
      return PdfInspectionResult(
        pageCount: count,
        originalBytes: bytes.length,
        sha256Hex: hash,
        isLikelyScanned: likelyScan,
        isPdfHeaderValid: true,
        bytesPerPage: perPage,
      );
    } finally {
      await doc.dispose();
    }
  }

  /// Builds a compressed PDF directly from camera/gallery note photos.
  Future<PdfOptimizationResult> buildPdfFromImages(
    List<Uint8List> imageBytesList, {
    bool grayscale = false,
    int maxWidthPx = 1500,
    int jpegQuality = 74,
  }) async {
    final pdfDoc = pw.Document(compress: true);
    int rawTotal = 0;
    Uint8List? firstThumb;

    for (var i = 0; i < imageBytesList.length; i++) {
      final raw = imageBytesList[i];
      rawTotal += raw.length;
      final decoded = img.decodeImage(raw);
      if (decoded == null) continue;

      img.Image processed = decoded;
      if (processed.width > maxWidthPx) {
        processed = img.copyResize(processed, width: maxWidthPx);
      }
      if (grayscale) {
        processed = img.grayscale(processed);
      }

      final compressedJpg = Uint8List.fromList(
        img.encodeJpg(processed, quality: jpegQuality),
      );
      if (i == 0) {
        final thumbImg = processed.width > 360
            ? img.copyResize(processed, width: 360)
            : processed;
        firstThumb = Uint8List.fromList(img.encodeJpg(thumbImg, quality: 70));
      }

      final memImage = pw.MemoryImage(compressedJpg);
      pdfDoc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(
            processed.width.toDouble(),
            processed.height.toDouble(),
          ),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(memImage, fit: pw.BoxFit.contain),
        ),
      );
    }

    final saved = await pdfDoc.save();
    return PdfOptimizationResult(
      bytes: saved,
      sha256Hex: computeSha256(saved),
      pageCount: imageBytesList.length,
      originalBytes: rawTotal,
      optimizedBytes: saved.length,
      wasRecompressed: true,
      thumbnailJpeg: firstThumb,
    );
  }

  /// Downsamples bloated scanned PDFs using pdfrx + JPEG re-encoding, keeping
  /// the original file automatically if recompression is not smaller.
  Future<PdfOptimizationResult> optimizePdf(
    Uint8List sourceBytes, {
    required bool downsampleScans,
    bool grayscale = false,
    int maxWidthPx = 1400,
    int jpegQuality = 72,
  }) async {
    final doc = await PdfDocument.openData(
      sourceBytes,
      sourceName: 'opt_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    try {
      final pageCount = doc.pages.length;
      final firstThumb = await _renderThumbnail(doc);

      if (!downsampleScans || pageCount == 0) {
        return PdfOptimizationResult(
          bytes: sourceBytes,
          sha256Hex: computeSha256(sourceBytes),
          pageCount: pageCount,
          originalBytes: sourceBytes.length,
          optimizedBytes: sourceBytes.length,
          wasRecompressed: false,
          thumbnailJpeg: firstThumb,
        );
      }

      final rebuilt = pw.Document(compress: true);
      for (final page in doc.pages) {
        final scale = page.width > 0
            ? (maxWidthPx / page.width).clamp(0.5, 2.0)
            : 1.5;
        final targetW = (page.width * scale).roundToDouble();
        final targetH = (page.height * scale).roundToDouble();

        final pdfImg = await page.render(
          fullWidth: targetW,
          fullHeight: targetH,
        );
        if (pdfImg == null) continue;

        final uiImage = await pdfImg.createImage();
        pdfImg.dispose();
        final pngData = await uiImage.toByteData(
          format: ui.ImageByteFormat.png,
        );
        uiImage.dispose();
        if (pngData == null) continue;

        final decoded = img.decodePng(pngData.buffer.asUint8List());
        if (decoded == null) continue;

        final processed = grayscale ? img.grayscale(decoded) : decoded;
        final jpg = Uint8List.fromList(
          img.encodeJpg(processed, quality: jpegQuality),
        );

        final memImage = pw.MemoryImage(jpg);
        rebuilt.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(page.width, page.height),
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(memImage, fit: pw.BoxFit.contain),
          ),
        );
      }

      final candidateBytes = await rebuilt.save();
      final useRebuilt = candidateBytes.length < sourceBytes.length;
      final chosen = useRebuilt ? candidateBytes : sourceBytes;

      return PdfOptimizationResult(
        bytes: chosen,
        sha256Hex: computeSha256(chosen),
        pageCount: pageCount,
        originalBytes: sourceBytes.length,
        optimizedBytes: chosen.length,
        wasRecompressed: useRebuilt,
        thumbnailJpeg: firstThumb,
      );
    } finally {
      await doc.dispose();
    }
  }

  Future<Uint8List?> _renderThumbnail(PdfDocument doc) async {
    if (doc.pages.isEmpty) return null;
    final page = doc.pages.first;
    final pdfImg = await page.render(
      fullWidth: 360,
      fullHeight: page.width > 0 ? 360 * (page.height / page.width) : 480,
    );
    if (pdfImg == null) return null;
    final uiImage = await pdfImg.createImage();
    pdfImg.dispose();
    final pngData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    uiImage.dispose();
    if (pngData == null) return null;
    final decoded = img.decodePng(pngData.buffer.asUint8List());
    if (decoded == null) return null;
    return Uint8List.fromList(img.encodeJpg(decoded, quality: 72));
  }
}
