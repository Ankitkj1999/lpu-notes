enum AcademicNodeKind {
  school('school', 'School'),
  program('program', 'Program'),
  scheme('scheme', 'Scheme'),
  semester('semester', 'Semester'),
  course('course', 'Course'),
  folder('folder', 'Folder');

  const AcademicNodeKind(this.value, this.label);
  final String value;
  final String label;

  static AcademicNodeKind fromValue(String? raw) {
    return AcademicNodeKind.values.firstWhere(
      (k) => k.value == raw,
      orElse: () => AcademicNodeKind.folder,
    );
  }
}

class SyllabusUnit {
  const SyllabusUnit({
    required this.unit,
    required this.title,
    this.topics = const <String>[],
  });

  final int unit;
  final String title;
  final List<String> topics;

  factory SyllabusUnit.fromMap(Map<String, dynamic> map) {
    final rawTopics = map['topics'];
    return SyllabusUnit(
      unit: (map['unit'] as num?)?.toInt() ?? 1,
      title: (map['title'] as String?) ?? '',
      topics: rawTopics is List
          ? rawTopics.map((e) => e.toString()).toList()
          : const <String>[],
    );
  }

  Map<String, dynamic> toMap() => {
        'unit': unit,
        'title': title,
        'topics': topics,
      };
}

class SyllabusBlock {
  const SyllabusBlock({
    this.version,
    this.units = const <SyllabusUnit>[],
    this.syllabusPdfMaterialId,
  });

  final String? version;
  final List<SyllabusUnit> units;
  final String? syllabusPdfMaterialId;

  bool get hasContent =>
      units.isNotEmpty ||
      (syllabusPdfMaterialId != null && syllabusPdfMaterialId!.isNotEmpty);

  factory SyllabusBlock.fromMap(Map<String, dynamic> map) {
    final rawUnits = map['units'];
    return SyllabusBlock(
      version: map['version'] as String?,
      syllabusPdfMaterialId: map['syllabusPdfMaterialId'] as String?,
      units: rawUnits is List
          ? rawUnits
              .whereType<Map>()
              .map((u) => SyllabusUnit.fromMap(Map<String, dynamic>.from(u)))
              .toList()
          : const <SyllabusUnit>[],
    );
  }

  Map<String, dynamic> toMap() => {
        if (version != null) 'version': version,
        if (syllabusPdfMaterialId != null)
          'syllabusPdfMaterialId': syllabusPdfMaterialId,
        'units': units.map((u) => u.toMap()).toList(),
      };
}

class NoticeBlock {
  const NoticeBlock({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  bool get hasContent => title.trim().isNotEmpty || body.trim().isNotEmpty;

  factory NoticeBlock.fromMap(Map<String, dynamic> map) {
    return NoticeBlock(
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() => {'title': title, 'body': body};
}

class NodeInfoBlock {
  const NodeInfoBlock({
    this.degreeLevel,
    this.duration,
    this.credits,
    this.category,
    this.summary,
  });

  final String? degreeLevel;
  final String? duration;
  final int? credits;
  final String? category;
  final String? summary;

  bool get hasContent =>
      (degreeLevel?.isNotEmpty ?? false) ||
      (duration?.isNotEmpty ?? false) ||
      credits != null ||
      (category?.isNotEmpty ?? false) ||
      (summary?.isNotEmpty ?? false);

  factory NodeInfoBlock.fromMap(Map<String, dynamic> map) {
    return NodeInfoBlock(
      degreeLevel: map['degreeLevel'] as String?,
      duration: map['duration'] as String?,
      credits: (map['credits'] as num?)?.toInt(),
      category: map['category'] as String?,
      summary: map['summary'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        if (degreeLevel != null) 'degreeLevel': degreeLevel,
        if (duration != null) 'duration': duration,
        if (credits != null) 'credits': credits,
        if (category != null) 'category': category,
        if (summary != null) 'summary': summary,
      };
}

/// Optional composable content blocks attached to any folder node.
/// Empty/missing blocks are not rendered in the UI.
class NodeBlocks {
  const NodeBlocks({
    this.syllabus,
    this.notice,
    this.info,
  });

  final SyllabusBlock? syllabus;
  final NoticeBlock? notice;
  final NodeInfoBlock? info;

  factory NodeBlocks.fromMap(Map<String, dynamic>? map) {
    if (map == null || map.isEmpty) return const NodeBlocks();
    final rawSyllabus = map['syllabus'];
    final rawNotice = map['notice'];
    final rawInfo = map['info'];
    return NodeBlocks(
      syllabus: rawSyllabus is Map
          ? SyllabusBlock.fromMap(Map<String, dynamic>.from(rawSyllabus))
          : null,
      notice: rawNotice is Map
          ? NoticeBlock.fromMap(Map<String, dynamic>.from(rawNotice))
          : null,
      info: rawInfo is Map
          ? NodeInfoBlock.fromMap(Map<String, dynamic>.from(rawInfo))
          : null,
    );
  }

  Map<String, dynamic> toMap() => {
        if (syllabus != null && syllabus!.hasContent)
          'syllabus': syllabus!.toMap(),
        if (notice != null && notice!.hasContent) 'notice': notice!.toMap(),
        if (info != null && info!.hasContent) 'info': info!.toMap(),
      };
}

/// Unified Drive-style academic node supporting arbitrary nesting:
/// School -> Program -> Scheme (optional) -> Semester -> Course -> Subfolders.
class AcademicNode {
  const AcademicNode({
    required this.id,
    required this.parentId,
    required this.kind,
    required this.title,
    required this.slug,
    required this.order,
    this.code,
    this.pathIds = const <String>[],
    this.linkTargetId,
    this.blocks = const NodeBlocks(),
    this.isVisible = true,
    this.materialCount = 0,
  });

  final String id;
  final String? parentId;
  final AcademicNodeKind kind;
  final String title;
  final String? code;
  final String slug;
  final int order;
  final List<String> pathIds;

  /// Optional symlink pointing to a canonical course node so shared subjects
  /// (e.g. INT108 across CSE & ECE) share notes without duplicating uploads.
  final String? linkTargetId;
  final NodeBlocks blocks;
  final bool isVisible;
  final int materialCount;

  bool get isSymlink => linkTargetId != null && linkTargetId!.isNotEmpty;

  String get effectiveId => isSymlink ? linkTargetId! : id;

  factory AcademicNode.fromMap(Map<String, dynamic> map) {
    final rawPath = map['pathIds'];
    final rawBlocks = map['blocks'];
    return AcademicNode(
      id: (map['id'] as String?) ?? '',
      parentId: map['parentId'] as String?,
      kind: AcademicNodeKind.fromValue(map['kind'] as String?),
      title: (map['title'] as String?) ?? 'Untitled',
      code: map['code'] as String?,
      slug: (map['slug'] as String?) ?? '',
      order: (map['order'] as num?)?.toInt() ?? 0,
      pathIds: rawPath is List
          ? rawPath.map((e) => e.toString()).toList()
          : const <String>[],
      linkTargetId: map['linkTargetId'] as String?,
      blocks: rawBlocks is Map
          ? NodeBlocks.fromMap(Map<String, dynamic>.from(rawBlocks))
          : const NodeBlocks(),
      isVisible: (map['isVisible'] as bool?) ?? true,
      materialCount: (map['materialCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'parentId': parentId,
        'kind': kind.value,
        'title': title,
        'code': code,
        'slug': slug,
        'order': order,
        'pathIds': pathIds,
        'linkTargetId': linkTargetId,
        'blocks': blocks.toMap(),
        'isVisible': isVisible,
        'materialCount': materialCount,
      };
}
