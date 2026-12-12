import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';

class CatalogService {
  CatalogService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  static const _cachedSnapshotKey = 'lpu_catalog_snapshot_json_v1';
  static const _cachedEtagKey = 'lpu_catalog_snapshot_etag_v1';

  final http.Client _httpClient;

  /// Fetches catalog tree from edge-cached Worker JSON first (0 Firestore reads),
  /// falling back to local device cache and bundled starter_catalog.json.
  Future<List<AcademicNode>> loadCatalogNodes() async {
    final prefs = await SharedPreferences.getInstance();

    if (AppConfig.isWorkerConfigured) {
      try {
        final uri = Uri.parse(
          '${AppConfig.normalizedWorkerUrl}/v1/catalog/snapshot',
        );
        final savedEtag = prefs.getString(_cachedEtagKey);
        final res = await _httpClient.get(
          uri,
          headers: {
            if (savedEtag != null && savedEtag.isNotEmpty)
              'If-None-Match': savedEtag,
          },
        );

        if (res.statusCode == 200) {
          await prefs.setString(_cachedSnapshotKey, res.body);
          final etag = res.headers['etag'];
          if (etag != null) {
            await prefs.setString(_cachedEtagKey, etag);
          }
          return _parseCatalogJson(res.body);
        }

        if (res.statusCode == 304) {
          final cached = prefs.getString(_cachedSnapshotKey);
          if (cached != null) return _parseCatalogJson(cached);
        }
      } catch (_) {
        // Fall through to cached or bundled starter catalog
      }
    }

    final localCached = prefs.getString(_cachedSnapshotKey);
    if (localCached != null && localCached.isNotEmpty) {
      try {
        return _parseCatalogJson(localCached);
      } catch (_) {}
    }

    final assetJson = await rootBundle.loadString('assets/starter_catalog.json');
    return _parseCatalogJson(assetJson);
  }

  List<AcademicNode> _parseCatalogJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawNodes = decoded['nodes'] as List<dynamic>? ?? const [];
    return rawNodes
        .whereType<Map>()
        .map((m) => AcademicNode.fromMap(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));
  }

  /// Admin/Moderator live read directly from Firestore (includes hidden draft nodes).
  Future<List<AcademicNode>> loadLiveFirestoreNodes() async {
    if (!AppConfig.isFirebaseConfigured) {
      return loadCatalogNodes();
    }
    final snap = await FirebaseFirestore.instance
        .collection('nodes')
        .orderBy('order')
        .get();
    return snap.docs.map((d) {
      final map = Map<String, dynamic>.from(d.data());
      map['id'] ??= d.id;
      return AcademicNode.fromMap(map);
    }).toList();
  }

  Future<void> upsertNode(AcademicNode node, {required String actorUid}) async {
    if (!AppConfig.isFirebaseConfigured) return;
    final ref = FirebaseFirestore.instance.collection('nodes').doc(node.id);
    final snap = await ref.get();
    final data = node.toMap();
    data['updatedBy'] = actorUid;
    data['updatedAt'] = FieldValue.serverTimestamp();
    if (!snap.exists) {
      data['createdBy'] = actorUid;
      data['createdAt'] = FieldValue.serverTimestamp();
    }
    await ref.set(data, SetOptions(merge: true));
  }

  Future<void> deleteNode(String nodeId) async {
    if (!AppConfig.isFirebaseConfigured) return;
    await FirebaseFirestore.instance.collection('nodes').doc(nodeId).delete();
  }

  Future<void> submitSuggestion({
    required SuggestionType type,
    required String title,
    required String details,
    required String submitterUid,
    required String submitterName,
    String? parentNodeId,
    String? targetNodeId,
    String? syllabusText,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return;
    final doc = FirebaseFirestore.instance.collection('suggestions').doc();
    await doc.set({
      'id': doc.id,
      'parentNodeId': parentNodeId,
      'targetNodeId': targetNodeId,
      'suggestionType': type.value,
      'title': title,
      'details': details,
      'syllabusText': syllabusText,
      'status': 'pending',
      'submitterUid': submitterUid,
      'submitterName': submitterName,
      'reviewedBy': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<SuggestionItem>> fetchPendingSuggestions() async {
    if (!AppConfig.isFirebaseConfigured) return const [];
    final snap = await FirebaseFirestore.instance
        .collection('suggestions')
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .get();
    return snap.docs
        .map((d) => SuggestionItem.fromMap(d.id, d.data()))
        .toList();
  }

  Future<void> reviewSuggestion({
    required String suggestionId,
    required bool approve,
    required String reviewerUid,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return;
    await FirebaseFirestore.instance
        .collection('suggestions')
        .doc(suggestionId)
        .update({
      'status': approve ? 'approved' : 'rejected',
      'reviewedBy': reviewerUid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
