import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:lpu_notes/data/services/worker_api_service.dart';

class MaterialRepository {
  MaterialRepository({
    EncryptedCacheService? cacheService,
    WorkerApiService? workerApiService,
  })  : _cacheService = cacheService ?? EncryptedCacheService(),
        _workerApiService = workerApiService ?? WorkerApiService();

  final EncryptedCacheService _cacheService;
  final WorkerApiService _workerApiService;

  EncryptedCacheService get cacheService => _cacheService;

  Future<List<MaterialItem>> listPublishedForNode(String effectiveNodeId) async {
    if (!AppConfig.isFirebaseConfigured) {
      return _previewMaterialsFor(effectiveNodeId);
    }

    final snap = await FirebaseFirestore.instance
        .collection('materials')
        .where('nodeId', isEqualTo: effectiveNodeId)
        .where('status', isEqualTo: 'published')
        .orderBy('upvotes', descending: true)
        .limit(100)
        .get();

    return snap.docs
        .map((d) => MaterialItem.fromMap(d.id, d.data()))
        .toList();
  }

  Future<MaterialItem?> getMaterialById(String materialId) async {
    if (!AppConfig.isFirebaseConfigured) {
      return _previewMaterialById(materialId);
    }

    final doc = await FirebaseFirestore.instance
        .collection('materials')
        .doc(materialId)
        .get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return MaterialItem.fromMap(doc.id, data);
  }

  Future<MaterialItem?> findDuplicate({
    required String effectiveNodeId,
    required String sha256Hex,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return null;
    final snap = await FirebaseFirestore.instance
        .collection('materials')
        .where('nodeId', isEqualTo: effectiveNodeId)
        .where('sha256', isEqualTo: sha256Hex)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final doc = snap.docs.first;
    return MaterialItem.fromMap(doc.id, doc.data());
  }

  /// Loads decrypted PDF bytes from encrypted local cache if SHA-256 matches,
  /// otherwise fetches from authenticated Cloudflare Worker stream and caches it.
  Future<Uint8List> loadPdfBytes(
    MaterialItem item, {
    required String? idToken,
    bool pinOffline = false,
  }) async {
    final cached = await _cacheService.getDecryptedPdf(
      materialId: item.id,
      expectedSha256: item.sha256,
    );
    if (cached != null) {
      if (pinOffline) {
        await _cacheService.setPinned(item.id, true);
      }
      return cached;
    }

    if (!AppConfig.isFirebaseConfigured || !AppConfig.isWorkerConfigured) {
      final sample = await _buildPreviewSamplePdf(item);
      await _cacheService.putEncryptedPdf(
        materialId: item.id,
        title: item.title,
        courseCode: item.courseCode,
        sha256: item.sha256,
        plainPdfBytes: sample,
        pinned: pinOffline,
      );
      return sample;
    }

    if (idToken == null || idToken.isEmpty) {
      throw Exception('Authentication required to load study material.');
    }

    final bytes = await _workerApiService.downloadMaterialBytes(
      materialId: item.id,
      idToken: idToken,
    );

    await _cacheService.putEncryptedPdf(
      materialId: item.id,
      title: item.title,
      courseCode: item.courseCode,
      sha256: item.sha256,
      plainPdfBytes: bytes,
      pinned: pinOffline,
    );

    return bytes;
  }

  Future<String> submitUpload({
    required String effectiveNodeId,
    required String? courseCode,
    required String title,
    required String? description,
    required StudyMaterialType type,
    required Uint8List pdfBytes,
    required int pageCount,
    required String uploaderUid,
    required String uploaderName,
    required bool uploaderIsLpuVerified,
    required String idToken,
    Uint8List? thumbnailJpeg,
  }) async {
    final docRef = FirebaseFirestore.instance.collection('materials').doc();
    final materialId = docRef.id;

    final uploaded = await _workerApiService.uploadPdf(
      materialId: materialId,
      pdfBytes: pdfBytes,
      idToken: idToken,
    );

    String? thumbKey;
    if (thumbnailJpeg != null && thumbnailJpeg.isNotEmpty) {
      thumbKey = await _workerApiService.uploadThumbnail(
        materialId: materialId,
        thumbBytes: thumbnailJpeg,
        idToken: idToken,
      );
    }

    await docRef.set({
      'id': materialId,
      'nodeId': effectiveNodeId,
      'courseCode': courseCode,
      'title': title.trim(),
      'description': description?.trim(),
      'type': type.value,
      'r2Key': uploaded.r2Key,
      'thumbR2Key': thumbKey,
      'sha256': uploaded.sha256,
      'sizeBytes': uploaded.sizeBytes,
      'pageCount': pageCount < 1 ? 1 : pageCount,
      'status': 'pending',
      'rejectionReason': null,
      'uploaderUid': uploaderUid,
      'uploaderName': uploaderName,
      'uploaderIsLpuVerified': uploaderIsLpuVerified,
      'reviewedBy': null,
      'upvotes': 0,
      'version': 1,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return materialId;
  }

  Future<bool> hasUserUpvoted(String materialId, String uid) async {
    if (!AppConfig.isFirebaseConfigured) return false;
    final voteDoc = await FirebaseFirestore.instance
        .collection('materials')
        .doc(materialId)
        .collection('votes')
        .doc(uid)
        .get();
    return voteDoc.exists;
  }

  Future<bool> toggleUpvote(String materialId, String uid) async {
    if (!AppConfig.isFirebaseConfigured) return true;
    final db = FirebaseFirestore.instance;
    final matRef = db.collection('materials').doc(materialId);
    final voteRef = matRef.collection('votes').doc(uid);

    final voteSnap = await voteRef.get();
    final batch = db.batch();
    if (voteSnap.exists) {
      batch.delete(voteRef);
      batch.update(matRef, {'upvotes': FieldValue.increment(-1)});
      await batch.commit();
      return false;
    } else {
      batch.set(voteRef, {'createdAt': FieldValue.serverTimestamp()});
      batch.update(matRef, {'upvotes': FieldValue.increment(1)});
      await batch.commit();
      return true;
    }
  }

  Future<void> submitReport({
    required String materialId,
    required String reason,
    required String details,
    required String reporterUid,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return;
    final doc = FirebaseFirestore.instance.collection('reports').doc();
    await doc.set({
      'id': doc.id,
      'materialId': materialId,
      'reason': reason,
      'details': details,
      'reporterUid': reporterUid,
      'status': 'open',
      'resolvedBy': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<MaterialItem>> listPendingModeration() async {
    if (!AppConfig.isFirebaseConfigured) return const [];
    final snap = await FirebaseFirestore.instance
        .collection('materials')
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .get();
    return snap.docs.map((d) => MaterialItem.fromMap(d.id, d.data())).toList();
  }

  Future<void> moderate({
    required String materialId,
    required String action,
    required String idToken,
    String? rejectionReason,
  }) {
    return _workerApiService.moderateMaterial(
      materialId: materialId,
      action: action,
      idToken: idToken,
      rejectionReason: rejectionReason,
    );
  }

  List<MaterialItem> _previewMaterialsFor(String nodeId) {
    return _previewSeedMaterials
        .where((m) => m.nodeId == nodeId)
        .toList();
  }

  MaterialItem? _previewMaterialById(String id) {
    for (final m in _previewSeedMaterials) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<Uint8List> _buildPreviewSamplePdf(MaterialItem item) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'LPU Notes — Local Preview Sample',
              style: const pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Title: ${item.title}'),
            if (item.courseCode != null) pw.Text('Course: ${item.courseCode}'),
            pw.SizedBox(height: 16),
            pw.Text(
              'Firebase & Cloudflare Worker environment variables are not configured in this build, so this sample document is generated locally to verify the encrypted cache and in-app pdfrx viewer.',
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static const List<MaterialItem> _previewSeedMaterials = [
    MaterialItem(
      id: 'demo_cse306_notes',
      nodeId: 'course_cse306',
      courseCode: 'CSE306',
      title: 'Unit 1–3 Complete Computer Networks Handwritten Notes',
      description: 'Covers OSI/TCP-IP, subnetting numericals, and routing.',
      type: StudyMaterialType.notes,
      r2Key: 'demo/cse306_notes.pdf',
      sha256: 'demo_sha_cse306_notes',
      sizeBytes: 1840000,
      pageCount: 28,
      status: MaterialStatus.published,
      uploaderUid: 'demo_user',
      uploaderName: 'Aarav Sharma',
      uploaderIsLpuVerified: true,
      upvotes: 142,
    ),
    MaterialItem(
      id: 'demo_cse306_pyq',
      nodeId: 'folder_cse306_pyq',
      courseCode: 'CSE306',
      title: 'Mid-Term & End-Term Solved PYQs (2023–2025)',
      type: StudyMaterialType.pyq,
      r2Key: 'demo/cse306_pyq.pdf',
      sha256: 'demo_sha_cse306_pyq',
      sizeBytes: 920000,
      pageCount: 12,
      status: MaterialStatus.published,
      uploaderUid: 'demo_user_2',
      uploaderName: 'Priya Verma',
      uploaderIsLpuVerified: true,
      upvotes: 89,
    ),
    MaterialItem(
      id: 'demo_int108_notes',
      nodeId: 'course_int108',
      courseCode: 'INT108',
      title: 'Python Programming Quick Revision Cheatsheet',
      type: StudyMaterialType.cheatsheet,
      r2Key: 'demo/int108.pdf',
      sha256: 'demo_sha_int108',
      sizeBytes: 640000,
      pageCount: 8,
      status: MaterialStatus.published,
      uploaderUid: 'demo_user',
      uploaderName: 'Rohan Mehta',
      uploaderIsLpuVerified: false,
      upvotes: 64,
    ),
  ];
}
