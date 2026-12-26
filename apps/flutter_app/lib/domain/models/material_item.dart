enum StudyMaterialType {
  syllabus('syllabus', 'Syllabus'),
  notes('notes', 'Notes'),
  ppt('ppt', 'Slides / PPT'),
  pyq('pyq', 'Tests & PYQs'),
  lab('lab', 'Lab Manual'),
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

enum MaterialFormat {
  pdf('pdf', 'PDF'),
  image('image', 'Image'),
  office('office', 'Office Doc'),
  text('text', 'Text');

  const MaterialFormat(this.value, this.label);
  final String value;
  final String label;

  static MaterialFormat fromValue(String? raw) {
    return MaterialFormat.values.firstWhere(
      (f) => f.value == raw,
      orElse: () => MaterialFormat.pdf,
    );
  }

  static MaterialFormat fromFileExt(String ext) {
    return switch (ext.toLowerCase().replaceAll('.', '')) {
      'pdf' => MaterialFormat.pdf,
      'jpg' || 'jpeg' || 'png' || 'webp' => MaterialFormat.image,
      'ppt' || 'pptx' || 'doc' || 'docx' => MaterialFormat.office,
      'txt' || 'md' => MaterialFormat.text,
      _ => MaterialFormat.office,
    };
  }

  static String mimeTypeForExt(String ext) {
    return switch (ext.toLowerCase().replaceAll('.', '')) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'doc' => 'application/msword',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt' => 'text/plain; charset=utf-8',
      'md' => 'text/markdown; charset=utf-8',
      _ => 'application/octet-stream',
    };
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

class MaterialFolderGroup {
  const MaterialFolderGroup({
    required this.key,
    required this.label,
    required this.items,
    this.unitNumber,
  });

  final String key;
  final String label;
  final int? unitNumber;
  final List<MaterialItem> items;
}

class MaterialItem {
  const MaterialItem({
    required this.id,
    required this.courseCode,
    required this.title,
    required this.type,
    required this.r2Key,
    required this.sha256,
    required this.sizeBytes,
    required this.pageCount,
    required this.status,
    required this.uploaderUid,
    required this.uploaderName,
    this.nodeId,
    this.description,
    this.format = MaterialFormat.pdf,
    this.mimeType = 'application/pdf',
    this.fileExt = 'pdf',
    this.originalFileName,
    this.term,
    this.folder,
    this.unit,
    this.unitTitle,
    this.thumbR2Key,
    this.rejectionReason,
    this.uploaderIsLpuVerified = false,
    this.upvotes = 0,
    this.version = 1,
    this.createdAt,
  });

  final String id;
  final String courseCode;
  final String? nodeId;
  final String title;
  final String? description;
  final StudyMaterialType type;
  final MaterialFormat format;
  final String mimeType;
  final String fileExt;
  final String? originalFileName;
  final String? term;
  final String? folder;
  final int? unit;
  final String? unitTitle;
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

  bool get isInlineViewable =>
      format == MaterialFormat.pdf ||
      format == MaterialFormat.image ||
      format == MaterialFormat.text;

  String get formatBadgeLabel {
    final cleanExt = fileExt.replaceAll('.', '').trim().toUpperCase();
    if (cleanExt.isNotEmpty) return cleanExt;
    return format.label.toUpperCase();
  }

  String get downloadFileName {
    final safeTitle = title
        .replaceAll(RegExp(r'[^a-zA-Z0-9._ -]+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final ext = fileExt.replaceAll('.', '').toLowerCase();
    final base = safeTitle.isEmpty ? id : safeTitle;
    return ext.isEmpty ? base : '$base.$ext';
  }

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Resolves the display folder label for this material:
  /// custom [folder] takes precedence so faculty/moderators can reorganize
  /// freely, otherwise falls back to numbered [unit] + optional [unitTitle].
  String? get folderLabel {
    final custom = folder?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    if (unit != null && unit! > 0) {
      final ut = unitTitle?.trim();
      return (ut != null && ut.isNotEmpty) ? 'Unit $unit · $ut' : 'Unit $unit';
    }
    return null;
  }

  int? get resolvedUnitNumber {
    final custom = folder?.trim();
    if (custom != null && custom.isNotEmpty) {
      final m = RegExp(r'^unit\s*[-_#]?\s*(\d+)\b', caseSensitive: false)
          .firstMatch(custom);
      return m != null ? int.tryParse(m.group(1)!) : null;
    }
    return (unit != null && unit! > 0) ? unit : null;
  }

  static ({String? folder, int? unit, String? unitTitle}) parseFolderInput(
    String? raw,
  ) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return (folder: null, unit: null, unitTitle: null);
    }
    final m = RegExp(
      r'^unit\s*[-_#]?\s*(\d{1,2})(?:\s*[:·\-]\s*(.+))?$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (m != null) {
      final parsedUnit = int.tryParse(m.group(1)!);
      if (parsedUnit != null && parsedUnit >= 1 && parsedUnit <= 50) {
        final rawTitle = m.group(2)?.trim();
        final cleanTitle =
            (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null;
        return (
          folder: null,
          unit: parsedUnit,
          unitTitle: cleanTitle != null && cleanTitle.length > 120
              ? cleanTitle.substring(0, 120)
              : cleanTitle,
        );
      }
    }
    return (
      folder: trimmed.length > 80 ? trimmed.substring(0, 80) : trimmed,
      unit: null,
      unitTitle: null,
    );
  }

  /// Groups materials by folder/unit in memory. Returns an empty list when no
  /// material in [materials] has a folder or unit (preserving flat display).
  static List<MaterialFolderGroup> groupByFolder(
    List<MaterialItem> materials,
  ) {
    if (materials.isEmpty || !materials.any((m) => m.folderLabel != null)) {
      return const [];
    }

    final buckets = <String, List<MaterialItem>>{};
    final unitByKey = <String, int?>{};
    final labelByKey = <String, String>{};
    final rankByKey = <String, (int tier, int num, String alpha)>{};

    for (final m in materials) {
      final label = m.folderLabel;
      if (label == null) {
        const key = '__general__';
        buckets.putIfAbsent(key, () => []).add(m);
        unitByKey[key] = null;
        labelByKey[key] = 'General';
        rankByKey[key] = const (2, 0, 'general');
        continue;
      }

      final uNum = m.resolvedUnitNumber;
      final key = uNum != null && (m.folder == null || m.folder!.trim().isEmpty)
          ? 'unit_$uNum'
          : 'folder_${label.toLowerCase()}';
      buckets.putIfAbsent(key, () => []).add(m);
      unitByKey[key] = uNum;
      // Prefer longest/most-descriptive label if multiple materials share unit_N
      final existingLabel = labelByKey[key];
      if (existingLabel == null || label.length > existingLabel.length) {
        labelByKey[key] = label;
      }
      rankByKey[key] = uNum != null
          ? (0, uNum, label.toLowerCase())
          : (1, 0, label.toLowerCase());
    }

    final keys = buckets.keys.toList()
      ..sort((a, b) {
        final ra = rankByKey[a]!;
        final rb = rankByKey[b]!;
        final t = ra.$1.compareTo(rb.$1);
        if (t != 0) return t;
        final n = ra.$2.compareTo(rb.$2);
        if (n != 0) return n;
        return ra.$3.compareTo(rb.$3);
      });

    return [
      for (final k in keys)
        MaterialFolderGroup(
          key: k,
          label: labelByKey[k]!,
          unitNumber: unitByKey[k],
          items: buckets[k]!,
        ),
    ];
  }

  MaterialItem copyWith({
    int? upvotes,
    String? folder,
    bool clearFolder = false,
    int? unit,
    bool clearUnit = false,
    String? unitTitle,
    bool clearUnitTitle = false,
  }) {
    return MaterialItem(
      id: id,
      courseCode: courseCode,
      nodeId: nodeId,
      title: title,
      description: description,
      type: type,
      format: format,
      mimeType: mimeType,
      fileExt: fileExt,
      originalFileName: originalFileName,
      term: term,
      folder: clearFolder ? null : (folder ?? this.folder),
      unit: clearUnit ? null : (unit ?? this.unit),
      unitTitle: clearUnitTitle ? null : (unitTitle ?? this.unitTitle),
      r2Key: r2Key,
      thumbR2Key: thumbR2Key,
      sha256: sha256,
      sizeBytes: sizeBytes,
      pageCount: pageCount,
      status: status,
      rejectionReason: rejectionReason,
      uploaderUid: uploaderUid,
      uploaderName: uploaderName,
      uploaderIsLpuVerified: uploaderIsLpuVerified,
      upvotes: upvotes ?? this.upvotes,
      version: version,
      createdAt: createdAt,
    );
  }

  factory MaterialItem.fromMap(String id, Map<String, dynamic> map) {
    final rawCreated = map['createdAt'];
    DateTime? created;
    if (rawCreated is DateTime) {
      created = rawCreated;
    } else if (rawCreated is String) {
      created = DateTime.tryParse(rawCreated);
    } else if (rawCreated != null) {
      try {
        created = (rawCreated as dynamic).toDate() as DateTime?;
      } catch (_) {}
    }

    final rawExt = (map['fileExt'] as String?) ??
        _inferExtFromKey((map['r2Key'] as String?) ?? '');
    final rawFormat = map['format'] as String?;
    final resolvedFormat = rawFormat != null
        ? MaterialFormat.fromValue(rawFormat)
        : MaterialFormat.fromFileExt(rawExt);
    final rawCourse = (map['courseCode'] as String?) ??
        (map['nodeId'] as String?) ??
        '';

    return MaterialItem(
      id: id,
      courseCode: rawCourse.trim().toUpperCase(),
      nodeId: map['nodeId'] as String?,
      title: (map['title'] as String?) ?? 'Untitled Document',
      description: map['description'] as String?,
      type: StudyMaterialType.fromValue(map['type'] as String?),
      format: resolvedFormat,
      mimeType: (map['mimeType'] as String?) ??
          MaterialFormat.mimeTypeForExt(rawExt),
      fileExt: rawExt,
      originalFileName: map['originalFileName'] as String?,
      term: map['term'] as String?,
      folder: map['folder'] as String?,
      unit: (map['unit'] as num?)?.toInt(),
      unitTitle: map['unitTitle'] as String?,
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

  static String _inferExtFromKey(String r2Key) {
    final idx = r2Key.lastIndexOf('.');
    if (idx < 0 || idx == r2Key.length - 1) return 'pdf';
    return r2Key.substring(idx + 1).toLowerCase();
  }
}
