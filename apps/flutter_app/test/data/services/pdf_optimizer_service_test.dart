import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lpu_notes/data/services/pdf_optimizer_service.dart';

void main() {
  group('PdfOptimizerService', () {
    test('validates PDF magic header and deterministic SHA-256', () {
      final valid = Uint8List.fromList(utf8.encode('%PDF-1.7\ncontent'));
      final invalid = Uint8List.fromList(utf8.encode('<html>not pdf</html>'));

      expect(PdfOptimizerService.hasPdfMagicHeader(valid), isTrue);
      expect(PdfOptimizerService.hasPdfMagicHeader(invalid), isFalse);

      final hashA = PdfOptimizerService.computeSha256(valid);
      final hashB = PdfOptimizerService.computeSha256(valid);
      expect(hashA, hasLength(64));
      expect(hashA, equals(hashB));
    });

    test('converts raw images into a valid compact PDF with thumbnail', () async {
      final canvas = img.Image(width: 240, height: 320);
      img.fill(canvas, color: img.ColorRgb8(240, 240, 240));
      final pngBytes = Uint8List.fromList(img.encodePng(canvas));

      final optimizer = PdfOptimizerService();
      final res = await optimizer.buildPdfFromImages(
        [pngBytes],
        grayscale: true,
      );

      expect(res.pageCount, equals(1));
      expect(PdfOptimizerService.hasPdfMagicHeader(res.bytes), isTrue);
      expect(res.sha256Hex, hasLength(64));
      expect(res.thumbnailJpeg, isNotNull);
    });
  });
}
