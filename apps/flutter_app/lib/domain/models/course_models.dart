class SchoolInfo {
  const SchoolInfo({
    required this.id,
    required this.title,
    required this.shortName,
    this.order = 0,
  });

  final String id;
  final String title;
  final String shortName;
  final int order;

  factory SchoolInfo.fromMap(Map<String, dynamic> map) {
    return SchoolInfo(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      shortName: (map['shortName'] as String?) ?? (map['title'] as String?) ?? '',
      order: (map['order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'shortName': shortName,
        'order': order,
      };
}

class CourseItem {
  const CourseItem({
    required this.code,
    required this.title,
    required this.prefix,
    required this.subjectCategory,
    this.schoolId,
    this.credits,
    this.ltp,
    this.semesterHint,
    this.syllabusPdfCount = 0,
    this.syllabusSourceTag,
    this.isVisible = true,
    this.materialCount = 0,
  });

  final String code;
  final String title;
  final String prefix;
  final String subjectCategory;
  final String? schoolId;
  final int? credits;
  final String? ltp;
  final String? semesterHint;
  final int syllabusPdfCount;
  final String? syllabusSourceTag;
  final bool isVisible;
  final int materialCount;

  bool get hasSyllabusHint => syllabusPdfCount > 0;

  String get searchHaystack =>
      '$code $title $prefix $subjectCategory ${semesterHint ?? ''}'.toLowerCase();

  factory CourseItem.fromMap(Map<String, dynamic> map) {
    final rawCode = ((map['code'] as String?) ?? (map['id'] as String?) ?? '')
        .trim()
        .toUpperCase();
    final inferredPrefix = rawCode.replaceAll(RegExp(r'\d.*$'), '');
    return CourseItem(
      code: rawCode,
      title: (map['title'] as String?) ?? rawCode,
      prefix: (map['prefix'] as String?) ?? inferredPrefix,
      subjectCategory: (map['subjectCategory'] as String?) ?? 'General',
      schoolId: map['schoolId'] as String?,
      credits: (map['credits'] as num?)?.toInt(),
      ltp: map['ltp'] as String?,
      semesterHint: map['semesterHint'] as String?,
      syllabusPdfCount: (map['syllabusPdfCount'] as num?)?.toInt() ?? 0,
      syllabusSourceTag: map['syllabusSourceTag'] as String?,
      isVisible: (map['isVisible'] as bool?) ?? true,
      materialCount: (map['materialCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'title': title,
        'prefix': prefix,
        'subjectCategory': subjectCategory,
        'schoolId': schoolId,
        'credits': credits,
        'ltp': ltp,
        'semesterHint': semesterHint,
        'syllabusPdfCount': syllabusPdfCount,
        'syllabusSourceTag': syllabusSourceTag,
        'isVisible': isVisible,
        'materialCount': materialCount,
      };
}

class CurriculumSemester {
  const CurriculumSemester({
    required this.semester,
    required this.label,
    this.courseCodes = const <String>[],
  });

  final int semester;
  final String label;
  final List<String> courseCodes;

  factory CurriculumSemester.fromMap(Map<String, dynamic> map) {
    final rawCodes = map['courseCodes'];
    return CurriculumSemester(
      semester: (map['semester'] as num?)?.toInt() ?? 1,
      label: (map['label'] as String?) ?? 'Semester',
      courseCodes: rawCodes is List
          ? rawCodes.map((e) => e.toString().trim().toUpperCase()).toList()
          : const <String>[],
    );
  }

  Map<String, dynamic> toMap() => {
        'semester': semester,
        'label': label,
        'courseCodes': courseCodes,
      };
}

class CurriculumItem {
  const CurriculumItem({
    required this.id,
    required this.title,
    this.programCode,
    this.schoolId,
    this.scheme,
    this.semesters = const <CurriculumSemester>[],
    this.isVisible = true,
  });

  final String id;
  final String title;
  final String? programCode;
  final String? schoolId;
  final String? scheme;
  final List<CurriculumSemester> semesters;
  final bool isVisible;

  List<String> get allCourseCodes {
    final seen = <String>{};
    final out = <String>[];
    for (final sem in semesters) {
      for (final c in sem.courseCodes) {
        if (seen.add(c)) out.add(c);
      }
    }
    return out;
  }

  factory CurriculumItem.fromMap(Map<String, dynamic> map) {
    final rawSems = map['semesters'];
    return CurriculumItem(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      programCode: map['programCode'] as String?,
      schoolId: map['schoolId'] as String?,
      scheme: map['scheme'] as String?,
      semesters: rawSems is List
          ? rawSems
              .whereType<Map>()
              .map((s) => CurriculumSemester.fromMap(Map<String, dynamic>.from(s)))
              .toList()
          : const <CurriculumSemester>[],
      isVisible: (map['isVisible'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'programCode': programCode,
        'schoolId': schoolId,
        'scheme': scheme,
        'semesters': semesters.map((s) => s.toMap()).toList(),
        'isVisible': isVisible,
      };
}
