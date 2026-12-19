import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/data/services/catalog_service.dart';
import 'package:lpu_notes/data/services/worker_api_service.dart';
import 'package:lpu_notes/domain/models/course_models.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';

class CatalogRepository extends ChangeNotifier {
  CatalogRepository({
    CatalogService? catalogService,
    WorkerApiService? workerApiService,
  })  : _catalogService = catalogService ?? CatalogService(),
        _workerApiService = workerApiService ?? WorkerApiService();

  static const String _savedCoursesPrefsKey = 'lpu_saved_courses_v2';

  final CatalogService _catalogService;
  final WorkerApiService _workerApiService;

  final Map<String, CourseItem> _coursesByCode = {};
  final Map<String, SchoolInfo> _schoolsById = {};
  List<SchoolInfo> _schools = [];
  List<CourseItem> _courses = [];
  List<CurriculumItem> _curricula = [];
  List<String> _savedCourseCodes = [];

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  List<SchoolInfo> get schools => _schools;
  List<CourseItem> get courses => _courses;
  List<CourseItem> get visibleCourses =>
      _courses.where((c) => c.isVisible).toList();
  List<CurriculumItem> get curricula => _curricula;

  List<String> get savedCourseCodes => List.unmodifiable(_savedCourseCodes);
  List<CourseItem> get savedCourses => _savedCourseCodes
      .map((code) => _coursesByCode[code])
      .whereType<CourseItem>()
      .where((c) => c.isVisible)
      .toList();

  bool isCourseSaved(String code) =>
      _savedCourseCodes.contains(code.trim().toUpperCase());

  Future<void> loadCatalog({bool includeHiddenAdminView = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _loadLocalSavedCourses();
      final data = includeHiddenAdminView
          ? await _catalogService.loadLiveFirestoreCatalog()
          : await _catalogService.loadCatalog();
      _index(data);
    } catch (e) {
      _error = 'Could not load LPU catalog: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _index(CatalogSnapshotData data) {
    _schools = data.schools;
    _schoolsById
      ..clear()
      ..addEntries(data.schools.map((s) => MapEntry(s.id, s)));

    _courses = data.courses;
    _coursesByCode
      ..clear()
      ..addEntries(data.courses.map((c) => MapEntry(c.code, c)));

    _curricula = data.curricula;
  }

  Future<void> _loadLocalSavedCourses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_savedCoursesPrefsKey);
      if (saved != null) {
        _savedCourseCodes =
            saved.map((e) => e.trim().toUpperCase()).where((e) => e.isNotEmpty).toSet().toList();
      }
    } catch (_) {}
  }

  Future<void> _persistLocalSavedCourses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_savedCoursesPrefsKey, _savedCourseCodes);
    } catch (_) {}
  }

  /// Merges remote savedCourseCodes from signed-in user profile without losing
  /// courses pinned while browsing as a guest.
  Future<void> mergeRemoteSavedCourses(List<String> remoteCodes) async {
    if (remoteCodes.isEmpty) return;
    final merged = <String>{
      ..._savedCourseCodes,
      ...remoteCodes
          .map((e) => e.trim().toUpperCase())
          .where((e) => e.isNotEmpty),
    }.toList();
    if (listEquals(merged, _savedCourseCodes)) return;
    _savedCourseCodes = merged;
    await _persistLocalSavedCourses();
    notifyListeners();
  }

  Future<bool> toggleSavedCourse(
    String rawCode, {
    Future<void> Function(List<String> codes)? onSyncRemote,
  }) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return false;
    final nowSaved = !_savedCourseCodes.contains(code);
    if (nowSaved) {
      _savedCourseCodes = [code, ..._savedCourseCodes];
    } else {
      _savedCourseCodes = _savedCourseCodes.where((c) => c != code).toList();
    }
    await _persistLocalSavedCourses();
    notifyListeners();
    if (onSyncRemote != null) {
      try {
        await onSyncRemote(_savedCourseCodes);
      } catch (_) {}
    }
    return nowSaved;
  }

  Future<void> addSavedCourses(
    Iterable<String> rawCodes, {
    Future<void> Function(List<String> codes)? onSyncRemote,
  }) async {
    final existing = _savedCourseCodes.toSet();
    final next = List<String>.from(_savedCourseCodes);
    var changed = false;
    for (final raw in rawCodes) {
      final code = raw.trim().toUpperCase();
      if (code.isNotEmpty && existing.add(code)) {
        next.add(code);
        changed = true;
      }
    }
    if (!changed) return;
    _savedCourseCodes = next;
    await _persistLocalSavedCourses();
    notifyListeners();
    if (onSyncRemote != null) {
      try {
        await onSyncRemote(_savedCourseCodes);
      } catch (_) {}
    }
  }

  CourseItem? getCourse(String? rawCode) {
    if (rawCode == null) return null;
    return _coursesByCode[rawCode.trim().toUpperCase()];
  }

  SchoolInfo? getSchool(String? id) {
    if (id == null) return null;
    return _schoolsById[id];
  }

  List<String> subjectCategories() {
    final counts = <String, int>{};
    for (final c in visibleCourses) {
      counts[c.subjectCategory] = (counts[c.subjectCategory] ?? 0) + 1;
    }
    final list = counts.keys.toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
    return list;
  }

  List<CourseItem> coursesInCategory(String? category) {
    if (category == null || category.isEmpty) return visibleCourses;
    return visibleCourses
        .where((c) => c.subjectCategory == category)
        .toList();
  }

  List<CurriculumItem> curriculaForSchool(String? schoolId) {
    if (schoolId == null || schoolId.isEmpty) return _curricula;
    return _curricula.where((c) => c.schoolId == schoolId).toList();
  }

  List<CourseItem> searchCourses(
    String query, {
    String? categoryFilter,
    int limit = 60,
  }) {
    final q = query.trim().toLowerCase();
    final tokens = q.isEmpty
        ? const <String>[]
        : q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    final pool = coursesInCategory(categoryFilter);
    if (tokens.isEmpty) return pool.take(limit).toList();

    final exactMatches = <CourseItem>[];
    final prefixMatches = <CourseItem>[];
    final otherMatches = <CourseItem>[];

    for (final course in pool) {
      final hay = course.searchHaystack;
      if (!tokens.every(hay.contains)) continue;
      final lowerCode = course.code.toLowerCase();
      if (lowerCode == q) {
        exactMatches.add(course);
      } else if (lowerCode.startsWith(q)) {
        prefixMatches.add(course);
      } else {
        otherMatches.add(course);
      }
    }

    return [...exactMatches, ...prefixMatches, ...otherMatches]
        .take(limit)
        .toList();
  }

  /// Curated starter courses shown before a student adds their own subjects.
  List<CourseItem> starterHighlights({int limit = 6}) {
    const preferred = ['CSE306', 'INT108', 'CSE202', 'MTH174', 'CSE205', 'PEA305'];
    final picked = <CourseItem>[];
    for (final code in preferred) {
      final item = _coursesByCode[code];
      if (item != null && item.isVisible) {
        picked.add(item);
      }
    }
    if (picked.length < limit) {
      for (final c in visibleCourses) {
        if (picked.any((p) => p.code == c.code)) continue;
        picked.add(c);
        if (picked.length >= limit) break;
      }
    }
    return picked.take(limit).toList();
  }

  Future<void> upsertCourse(
    CourseItem course, {
    required String actorUid,
  }) async {
    await _catalogService.upsertCourse(course, actorUid: actorUid);
    final updated = List<CourseItem>.from(_courses)
      ..removeWhere((c) => c.code == course.code)
      ..add(course)
      ..sort((a, b) => a.code.compareTo(b.code));
    _courses = updated;
    _coursesByCode[course.code] = course;
    notifyListeners();
  }

  Future<void> deleteCourse(String courseCode) async {
    final clean = courseCode.trim().toUpperCase();
    await _catalogService.deleteCourse(clean);
    _courses = _courses.where((c) => c.code != clean).toList();
    _coursesByCode.remove(clean);
    notifyListeners();
  }

  Future<int> publishSnapshot({required String idToken}) async {
    final count = await _workerApiService.publishCatalogSnapshot(idToken: idToken);
    await loadCatalog();
    return count;
  }

  Future<void> submitSuggestion({
    required SuggestionType type,
    required String title,
    required String details,
    required String submitterUid,
    required String submitterName,
    String? courseCode,
    String? syllabusText,
  }) {
    return _catalogService.submitSuggestion(
      type: type,
      title: title,
      details: details,
      submitterUid: submitterUid,
      submitterName: submitterName,
      courseCode: courseCode,
      syllabusText: syllabusText,
    );
  }

  Future<List<SuggestionItem>> fetchPendingSuggestions() {
    return _catalogService.fetchPendingSuggestions();
  }

  Stream<int> watchPendingSuggestionsCount() {
    return _catalogService.watchPendingSuggestionsCount();
  }

  Future<void> reviewSuggestion({
    required String suggestionId,
    required bool approve,
    required String reviewerUid,
  }) {
    return _catalogService.reviewSuggestion(
      suggestionId: suggestionId,
      approve: approve,
      reviewerUid: reviewerUid,
    );
  }
}
