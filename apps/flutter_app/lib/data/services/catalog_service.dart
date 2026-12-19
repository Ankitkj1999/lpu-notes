import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/course_models.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';

class CatalogSnapshotData {
  const CatalogSnapshotData({
    required this.schools,
    required this.courses,
    required this.curricula,
  });

  final List<SchoolInfo> schools;
  final List<CourseItem> courses;
  final List<CurriculumItem> curricula;
}

class CatalogService {
  CatalogService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  static const _cachedSnapshotKey = 'lpu_catalog_snapshot_json_v2';
  static const _cachedEtagKey = 'lpu_catalog_snapshot_etag_v2';

  final http.Client _httpClient;

  /// Fetches flat v2 catalog snapshot from edge-cached Worker JSON first
  /// (0 Firestore reads), falling back to local cache and bundled starter asset.
  Future<CatalogSnapshotData> loadCatalog() async {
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
          final parsed = _parseCatalogJson(res.body);
          if (parsed.courses.isNotEmpty) {
            await prefs.setString(_cachedSnapshotKey, res.body);
            final etag = res.headers['etag'];
            if (etag != null) {
              await prefs.setString(_cachedEtagKey, etag);
            }
            return parsed;
          }
        }

        if (res.statusCode == 304) {
          final cached = prefs.getString(_cachedSnapshotKey);
          if (cached != null && cached.isNotEmpty) {
            final parsed = _parseCatalogJson(cached);
            if (parsed.courses.isNotEmpty) return parsed;
          }
        }
      } catch (_) {
        // Fall through to cached or bundled starter catalog
      }
    }

    final localCached = prefs.getString(_cachedSnapshotKey);
    if (localCached != null && localCached.isNotEmpty) {
      try {
        final parsed = _parseCatalogJson(localCached);
        if (parsed.courses.isNotEmpty) return parsed;
      } catch (_) {}
    }

    final assetJson = await rootBundle.loadString('assets/starter_catalog.json');
    return _parseCatalogJson(assetJson);
  }

  CatalogSnapshotData _parseCatalogJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawSchools = decoded['schools'] as List<dynamic>? ?? const [];
    final rawCourses = decoded['courses'] as List<dynamic>? ?? const [];
    final rawCurricula = decoded['curricula'] as List<dynamic>? ?? const [];

    final schools = rawSchools
        .whereType<Map>()
        .map((m) => SchoolInfo.fromMap(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    final courses = rawCourses
        .whereType<Map>()
        .map((m) => CourseItem.fromMap(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));

    final curricula = rawCurricula
        .whereType<Map>()
        .map((m) => CurriculumItem.fromMap(Map<String, dynamic>.from(m)))
        .toList()
      ..sort((a, b) => a.title.compareTo(b.title));

    return CatalogSnapshotData(
      schools: schools,
      courses: courses,
      curricula: curricula,
    );
  }

  /// Admin/Moderator live read directly from Firestore (includes hidden drafts).
  Future<CatalogSnapshotData> loadLiveFirestoreCatalog() async {
    if (!AppConfig.isFirebaseConfigured) {
      return loadCatalog();
    }
    final coursesSnap = await FirebaseFirestore.instance
        .collection('courses')
        .orderBy('code')
        .get();
    final curriculaSnap = await FirebaseFirestore.instance
        .collection('curricula')
        .get();

    final assetFallback = await loadCatalog();
    final courses = coursesSnap.docs.map((d) {
      final map = Map<String, dynamic>.from(d.data());
      map['code'] ??= d.id;
      return CourseItem.fromMap(map);
    }).toList();
    final curricula = curriculaSnap.docs.map((d) {
      final map = Map<String, dynamic>.from(d.data());
      map['id'] ??= d.id;
      return CurriculumItem.fromMap(map);
    }).toList();

    return CatalogSnapshotData(
      schools: assetFallback.schools,
      courses: courses,
      curricula: curricula,
    );
  }

  Future<void> upsertCourse(CourseItem course, {required String actorUid}) async {
    if (!AppConfig.isFirebaseConfigured) return;
    final ref = FirebaseFirestore.instance.collection('courses').doc(course.code);
    final snap = await ref.get();
    final data = course.toMap();
    data['updatedBy'] = actorUid;
    data['updatedAt'] = FieldValue.serverTimestamp();
    if (!snap.exists) {
      data['createdBy'] = actorUid;
      data['createdAt'] = FieldValue.serverTimestamp();
    }
    await ref.set(data, SetOptions(merge: true));
  }

  Future<void> deleteCourse(String courseCode) async {
    if (!AppConfig.isFirebaseConfigured) return;
    await FirebaseFirestore.instance
        .collection('courses')
        .doc(courseCode.trim().toUpperCase())
        .delete();
  }

  Future<void> submitSuggestion({
    required SuggestionType type,
    required String title,
    required String details,
    required String submitterUid,
    required String submitterName,
    String? courseCode,
    String? parentNodeId,
    String? targetNodeId,
    String? syllabusText,
  }) async {
    if (!AppConfig.isFirebaseConfigured) return;
    final doc = FirebaseFirestore.instance.collection('suggestions').doc();
    await doc.set({
      'id': doc.id,
      'courseCode': courseCode?.trim().toUpperCase(),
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

  Stream<int> watchPendingSuggestionsCount() {
    if (!AppConfig.isFirebaseConfigured) return Stream.value(0);
    return FirebaseFirestore.instance
        .collection('suggestions')
        .where('status', isEqualTo: 'pending')
        .limit(99)
        .snapshots()
        .map((snap) => snap.docs.length);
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
