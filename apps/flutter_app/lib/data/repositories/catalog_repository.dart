import 'package:flutter/foundation.dart';

import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';
import 'package:lpu_notes/data/services/catalog_service.dart';
import 'package:lpu_notes/data/services/worker_api_service.dart';

class CatalogRepository extends ChangeNotifier {
  CatalogRepository({
    CatalogService? catalogService,
    WorkerApiService? workerApiService,
  })  : _catalogService = catalogService ?? CatalogService(),
        _workerApiService = workerApiService ?? WorkerApiService();

  final CatalogService _catalogService;
  final WorkerApiService _workerApiService;

  final Map<String, AcademicNode> _byId = {};
  final Map<String?, List<AcademicNode>> _childrenByParent = {};
  List<AcademicNode> _allNodes = [];

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  List<AcademicNode> get allNodes => _allNodes;

  Future<void> loadCatalog({bool includeHiddenAdminView = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final nodes = includeHiddenAdminView
          ? await _catalogService.loadLiveFirestoreNodes()
          : await _catalogService.loadCatalogNodes();
      _indexNodes(nodes);
    } catch (e) {
      _error = 'Could not load LPU catalog: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _indexNodes(List<AcademicNode> nodes) {
    _allNodes = nodes;
    _byId.clear();
    _childrenByParent.clear();

    for (final node in nodes) {
      _byId[node.id] = node;
      _childrenByParent.putIfAbsent(node.parentId, () => []).add(node);
    }

    for (final list in _childrenByParent.values) {
      list.sort((a, b) => a.order.compareTo(b.order));
    }
  }

  AcademicNode? getNode(String? id) {
    if (id == null) return null;
    return _byId[id];
  }

  /// Resolves symlinks (shared courses) safely while avoiding cycles.
  AcademicNode? resolveEffectiveNode(AcademicNode? node) {
    if (node == null) return null;
    var current = node;
    final visited = <String>{current.id};
    while (current.isSymlink) {
      final target = _byId[current.linkTargetId];
      if (target == null || visited.contains(target.id)) break;
      visited.add(target.id);
      current = target;
    }
    return current;
  }

  List<AcademicNode> childrenOf(String? parentId, {bool onlyVisible = true}) {
    final targetId = parentId == null
        ? null
        : (resolveEffectiveNode(_byId[parentId])?.id ?? parentId);
    final children = _childrenByParent[targetId] ?? const <AcademicNode>[];
    if (!onlyVisible) return children;
    return children.where((n) => n.isVisible).toList();
  }

  List<AcademicNode> breadcrumbsFor(String? nodeId) {
    final trail = <AcademicNode>[];
    final visited = <String>{};
    var current = _byId[nodeId];
    while (current != null && !visited.contains(current.id)) {
      visited.add(current.id);
      trail.add(current);
      current = current.parentId == null ? null : _byId[current.parentId];
    }
    return trail.reversed.toList();
  }

  List<AcademicNode> search(String query, {int limit = 30}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    final matches = <AcademicNode>[];
    for (final node in _allNodes) {
      if (!node.isVisible) continue;
      final haystack =
          '${node.title} ${node.code ?? ''} ${node.kind.label}'.toLowerCase();
      if (tokens.every(haystack.contains)) {
        matches.add(node);
        if (matches.length >= limit) break;
      }
    }
    return matches;
  }

  List<AcademicNode> programsList() {
    return _allNodes
        .where((n) => n.kind == AcademicNodeKind.program && n.isVisible)
        .toList();
  }

  int countByKind(AcademicNodeKind kind) {
    return _allNodes.where((n) => n.kind == kind && n.isVisible).length;
  }

  int visibleChildCount(String parentId) => childrenOf(parentId).length;

  /// Returns curated courses/schemes (prioritizing syllabi & non-symlinks) for quick home jump.
  List<AcademicNode> featuredQuickJumps({int limit = 4}) {
    final candidates = _allNodes.where((n) {
      if (!n.isVisible || n.isSymlink) return false;
      return n.kind == AcademicNodeKind.course ||
          n.kind == AcademicNodeKind.scheme;
    }).toList()
      ..sort((a, b) {
        final aScore =
            ((a.blocks.syllabus?.hasContent ?? false) ? 10 : 0) +
                (a.kind == AcademicNodeKind.course ? 4 : 1) +
                a.materialCount;
        final bScore =
            ((b.blocks.syllabus?.hasContent ?? false) ? 10 : 0) +
                (b.kind == AcademicNodeKind.course ? 4 : 1) +
                b.materialCount;
        return bScore.compareTo(aScore);
      });
    return candidates.take(limit).toList();
  }

  Future<void> upsertNode(AcademicNode node, {required String actorUid}) async {
    await _catalogService.upsertNode(node, actorUid: actorUid);
    final updated = List<AcademicNode>.from(_allNodes)
      ..removeWhere((n) => n.id == node.id)
      ..add(node);
    _indexNodes(updated);
    notifyListeners();
  }

  Future<void> deleteNode(String nodeId) async {
    await _catalogService.deleteNode(nodeId);
    final updated = _allNodes.where((n) => n.id != nodeId).toList();
    _indexNodes(updated);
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
    String? parentNodeId,
    String? targetNodeId,
    String? syllabusText,
  }) {
    return _catalogService.submitSuggestion(
      type: type,
      title: title,
      details: details,
      submitterUid: submitterUid,
      submitterName: submitterName,
      parentNodeId: parentNodeId,
      targetNodeId: targetNodeId,
      syllabusText: syllabusText,
    );
  }

  Future<List<SuggestionItem>> fetchPendingSuggestions() {
    return _catalogService.fetchPendingSuggestions();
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
