enum StudyMaterialType {
  notes('notes', 'Notes'),
  ppt('ppt', 'Slides / PPT'),
  pyq('pyq', 'PYQ'),
  lab('lab', 'Lab Manual'),
  syllabus('syllabus', 'Syllabus'),
  cheatsheet('cheatsheet', 'Cheatsheet');

  const StudyMaterialType(this.value, this.label);
  final String value;
  final String label;

  static StudyMaterialType fromValue(String? raw) {
    return StudyMaterialType.values.firstWhere(
      (t) => t.value == raw,
      orElse: () => StudyMaterialType.notes,
    );
  }
}

enum MaterialStatus {
  pending('pending', 'Pending Review'),
  published('published', 'Published'),
  rejected('rejected', 'Rejected'),
  archived('archived', 'Archived');

  const MaterialStatus(this.value, this.label);
  final String value;
  final String label;

  static MaterialStatus fromValue(String? raw) {
    return MaterialStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => MaterialStatus.pending,
    );
  }
}

class MaterialItem {
  const MaterialItem({
    required this.id,
    required this.nodeId,
    required this.title,
    required this.type,
    required this.r2Key,
    required this.sha256,
    required this.sizeBytes,
    required this.pageCount,
    required this.status,
    required this.uploaderUid,
    required this.uploaderName,
    this.courseCode,
    this.description,
    this.thumbR2Key,
    this.rejectionReason,
    this.uploaderIsLpuVerified = false,
    this.upvotes = 0,
    this.version = 1,
    this.createdAt,
  });

  final String id;
  final String nodeId;
  final String? courseCode;
  final String title;
  final String? description;
  final StudyMaterialType type;
  final String r2Key;
  final String? thumbR2Key;
  final String sha256;
  final int sizeBytes;
  final int pageCount;
  final MaterialStatus status;
  final String? rejectionReason;
  final String uploaderUid;
  final String uploaderName;
  final bool uploaderIsLpuVerified;
  final int upvotes;
  final int version;
  final DateTime? createdAt;

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  factory MaterialItem.fromMap(String id, Map<String, dynamic> map) {
    final rawCreated = map['createdAt'];
    DateTime? created;
    if (rawCreated is DateTime) {
      created = rawCreated;
    } else if (rawCreated is String) {
      created = DateTime.tryParse(rawCreated);
    } else if (rawCreated != null) {
      // Supports Firestore Timestamp.toDate() dynamically
      try {
        created = (rawCreated as dynamic).toDate() as DateTime?;
      } catch (_) {}
    }

    return MaterialItem(
      id: id,
      nodeId: (map['nodeId'] as String?) ?? '',
      courseCode: map['courseCode'] as String?,
      title: (map['title'] as String?) ?? 'Untitled Document',
      description: map['description'] as String?,
      type: StudyMaterialType.fromValue(map['type'] as String?),
      r2Key: (map['r2Key'] as String?) ?? '',
      thumbR2Key: map['thumbR2Key'] as String?,
      sha256: (map['sha256'] as String?) ?? '',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      pageCount: (map['pageCount'] as num?)?.toInt() ?? 1,
      status: MaterialStatus.fromValue(map['status'] as String?),
      rejectionReason: map['rejectionReason'] as String?,
      uploaderUid: (map['uploaderUid'] as String?) ?? '',
      uploaderName: (map['uploaderName'] as String?) ?? 'Student',
      uploaderIsLpuVerified: (map['uploaderIsLpuVerified'] as bool?) ?? false,
      upvotes: (map['upvotes'] as num?)?.toInt() ?? 0,
      version: (map['version'] as num?)?.toInt() ?? 1,
      createdAt: created,
    );
  }
}
