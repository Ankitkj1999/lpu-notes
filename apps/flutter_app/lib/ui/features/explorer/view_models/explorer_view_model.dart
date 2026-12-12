import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';

class ExplorerViewModel extends ChangeNotifier {
  ExplorerViewModel({
    required CatalogRepository catalogRepo,
    required MaterialRepository materialRepo,
  })  : _catalogRepo = catalogRepo,
        _materialRepo = materialRepo {
    _loadRecentIds();
  }

  static const String _recentPrefsKey = 'lpu_recent_nodes_v1';

  final CatalogRepository _catalogRepo;
  final MaterialRepository _materialRepo;

  String? _currentNodeId;
  String? get currentNodeId => _currentNodeId;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<String> _recentNodeIds = const [];
  List<AcademicNode> get recentNodes => _recentNodeIds
      .map(_catalogRepo.getNode)
      .whereType<AcademicNode>()
      .where((n) => n.isVisible)
      .toList();

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  StudyMaterialType? _typeFilter;
  StudyMaterialType? get typeFilter => _typeFilter;

  bool _isLoadingMaterials = false;
  bool get isLoadingMaterials => _isLoadingMaterials;

  String? _materialsError;
  String? get materialsError => _materialsError;

  List<MaterialItem> _materials = const [];
  final Map<String, bool> _cachedFlags = {};

  AcademicNode? get currentNode => _catalogRepo.getNode(_currentNodeId);
  AcademicNode? get effectiveNode =>
      _catalogRepo.resolveEffectiveNode(currentNode);

  List<AcademicNode> get breadcrumbs =>
      _catalogRepo.breadcrumbsFor(_currentNodeId);

  List<AcademicNode> get childFolders => _catalogRepo.childrenOf(_currentNodeId);

  List<AcademicNode> get searchResults => _catalogRepo.search(_searchQuery);

  List<MaterialItem> get filteredMaterials {
    if (_typeFilter == null) return _materials;
    return _materials.where((m) => m.type == _typeFilter).toList();
  }

  List<MaterialItem> get allMaterials => _materials;

  bool isMaterialCached(String materialId) => _cachedFlags[materialId] ?? false;

  Future<void> _loadRecentIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_recentPrefsKey);
      if (!_disposed && saved != null && saved.isNotEmpty) {
        _recentNodeIds = saved;
        notifyListeners();
      }
    } catch (_) {
      // Non-fatal in constrained or headless test environments
    }
  }

  Future<void> _recordRecent(AcademicNode node) async {
    if (node.kind == AcademicNodeKind.school) return;
    final next = [
      node.id,
      ..._recentNodeIds.where((id) => id != node.id),
    ].take(4).toList();
    _recentNodeIds = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentPrefsKey, next);
    } catch (_) {
      // Ignore storage failures
    }
  }

  Future<void> openNode(String? nodeId) async {
    _currentNodeId = nodeId;
    _typeFilter = null;
    _materials = const [];
    final opened = currentNode;
    if (opened != null) {
      _recordRecent(opened);
    }
    notifyListeners();

    final target = effectiveNode;
    if (target == null) return;

    final shouldFetchMaterials = target.kind == AcademicNodeKind.course ||
        target.kind == AcademicNodeKind.folder ||
        target.materialCount > 0;
    if (!shouldFetchMaterials) return;

    await reloadMaterials();
  }

  Future<void> reloadMaterials() async {
    final target = effectiveNode;
    if (target == null) return;
    _isLoadingMaterials = true;
    _materialsError = null;
    notifyListeners();

    try {
      _materials = await _materialRepo.listPublishedForNode(target.id);
      _cachedFlags.clear();
      for (final m in _materials) {
        _cachedFlags[m.id] =
            await _materialRepo.cacheService.isCached(m.id, m.sha256);
      }
    } catch (e) {
      _materialsError = 'Could not load materials yet: $e';
    } finally {
      _isLoadingMaterials = false;
      notifyListeners();
    }
  }

  void setSearchQuery(String value) {
    _searchQuery = value;
    notifyListeners();
  }

  void setTypeFilter(StudyMaterialType? filter) {
    _typeFilter = filter;
    notifyListeners();
  }

  Future<void> toggleUpvote(MaterialItem item, String uid) async {
    final upvoted = await _materialRepo.toggleUpvote(item.id, uid);
    _materials = _materials.map((m) {
      if (m.id != item.id) return m;
      final delta = upvoted ? 1 : -1;
      return MaterialItem(
        id: m.id,
        nodeId: m.nodeId,
        courseCode: m.courseCode,
        title: m.title,
        description: m.description,
        type: m.type,
        r2Key: m.r2Key,
        thumbR2Key: m.thumbR2Key,
        sha256: m.sha256,
        sizeBytes: m.sizeBytes,
        pageCount: m.pageCount,
        status: m.status,
        uploaderUid: m.uploaderUid,
        uploaderName: m.uploaderName,
        uploaderIsLpuVerified: m.uploaderIsLpuVerified,
        upvotes: (m.upvotes + delta).clamp(0, 999999),
        version: m.version,
        createdAt: m.createdAt,
      );
    }).toList();
    notifyListeners();
  }

  Future<void> submitSuggestion({
    required SuggestionType type,
    required String title,
    required String details,
    required String submitterUid,
    required String submitterName,
    String? syllabusText,
  }) {
    return _catalogRepo.submitSuggestion(
      type: type,
      title: title,
      details: details,
      submitterUid: submitterUid,
      submitterName: submitterName,
      parentNodeId: currentNode?.id,
      targetNodeId: effectiveNode?.id,
      syllabusText: syllabusText,
    );
  }
}
