import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'package:lpu_notes/config/app_config.dart';

class WorkerUploadResponse {
  const WorkerUploadResponse({
    required this.materialId,
    required this.r2Key,
    required this.sha256,
    required this.sizeBytes,
    this.format = 'pdf',
    this.mimeType = 'application/pdf',
    this.fileExt = 'pdf',
  });

  final String materialId;
  final String r2Key;
  final String sha256;
  final int sizeBytes;
  final String format;
  final String mimeType;
  final String fileExt;
}

class WorkerApiService {
  WorkerApiService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  Uri _uri(String path) => Uri.parse('${AppConfig.normalizedWorkerUrl}$path');

  Future<WorkerUploadResponse> uploadFile({
    required String materialId,
    required Uint8List bytes,
    required String fileExt,
    required String mimeType,
    required String idToken,
    String? fileName,
  }) async {
    final cleanExt = fileExt.replaceAll('.', '').toLowerCase();
    final response = await _httpClient.post(
      _uri('/v1/uploads/file'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': mimeType,
        'X-Material-Id': materialId,
        'X-File-Ext': cleanExt,
        if (fileName != null && fileName.isNotEmpty) 'X-File-Name': fileName,
      },
      body: bytes,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('File upload failed (${response.statusCode}): ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return WorkerUploadResponse(
      materialId: data['materialId'] as String,
      r2Key: data['r2Key'] as String,
      sha256: data['sha256'] as String,
      sizeBytes: (data['sizeBytes'] as num).toInt(),
      format: (data['format'] as String?) ?? 'pdf',
      mimeType: (data['mimeType'] as String?) ?? mimeType,
      fileExt: (data['fileExt'] as String?) ?? cleanExt,
    );
  }

  Future<WorkerUploadResponse> uploadPdf({
    required String materialId,
    required Uint8List pdfBytes,
    required String idToken,
  }) {
    return uploadFile(
      materialId: materialId,
      bytes: pdfBytes,
      fileExt: 'pdf',
      mimeType: 'application/pdf',
      idToken: idToken,
    );
  }

  Future<String?> uploadThumbnail({
    required String materialId,
    required Uint8List thumbBytes,
    required String idToken,
  }) async {
    final response = await _httpClient.post(
      _uri('/v1/uploads/thumb'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'image/jpeg',
        'X-Material-Id': materialId,
      },
      body: thumbBytes,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['thumbR2Key'] as String?;
  }

  Future<Uint8List> downloadMaterialBytes({
    required String materialId,
    required String idToken,
    bool asAttachment = false,
  }) async {
    final suffix = asAttachment ? '?download=1' : '';
    final response = await _httpClient.get(
      _uri('/v1/materials/$materialId/stream$suffix'),
      headers: {
        'Authorization': 'Bearer $idToken',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to load material ($materialId): ${response.statusCode}',
      );
    }
    return response.bodyBytes;
  }

  Future<void> moderateMaterial({
    required String materialId,
    required String action, // 'approve' | 'reject' | 'archive'
    required String idToken,
    String? rejectionReason,
  }) async {
    final response = await _httpClient.post(
      _uri('/v1/materials/$materialId/moderate'),
      headers: {
        'Authorization': 'Bearer $idToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'action': action,
        if (rejectionReason != null) 'rejectionReason': rejectionReason,
      }),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Moderation failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  Future<int> publishCatalogSnapshot({required String idToken}) async {
    final response = await _httpClient.post(
      _uri('/v1/catalog/publish'),
      headers: {'Authorization': 'Bearer $idToken'},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Catalog publish failed (${response.statusCode}): ${response.body}',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['courseCount'] as num?)?.toInt() ??
        (data['nodeCount'] as num?)?.toInt() ??
        0;
  }
}
