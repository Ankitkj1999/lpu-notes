import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Saves bytes to the app's downloads/documents directory on mobile & desktop.
/// Returns the saved file path (or null if saving failed).
Future<String?> saveOrDownloadFile({
  required String filename,
  required String mimeType,
  required Uint8List bytes,
}) async {
  try {
    final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    Directory? dir;
    try {
      dir = await getDownloadsDirectory();
    } catch (_) {
      dir = null;
    }
    dir ??= await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Native platforms view inline inside the app; new-tab open is web-only.
Future<bool> openBytesInNewTab({
  required String mimeType,
  required Uint8List bytes,
}) async {
  return false;
}
