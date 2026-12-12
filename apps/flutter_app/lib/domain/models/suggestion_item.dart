enum SuggestionType {
  newFolder('new_folder', 'Missing Folder / Semester / Scheme'),
  newCourse('new_course', 'Missing Subject / Course'),
  syllabusUpdate('syllabus_update', 'Contribute / Update Syllabus'),
  correction('correction', 'Curriculum Correction');

  const SuggestionType(this.value, this.label);
  final String value;
  final String label;

  static SuggestionType fromValue(String? raw) {
    return SuggestionType.values.firstWhere(
      (t) => t.value == raw,
      orElse: () => SuggestionType.syllabusUpdate,
    );
  }
}

class SuggestionItem {
  const SuggestionItem({
    required this.id,
    required this.suggestionType,
    required this.title,
    required this.details,
    required this.status,
    required this.submitterUid,
    required this.submitterName,
    this.parentNodeId,
    this.targetNodeId,
    this.syllabusText,
  });

  final String id;
  final String? parentNodeId;
  final String? targetNodeId;
  final SuggestionType suggestionType;
  final String title;
  final String details;
  final String? syllabusText;
  final String status;
  final String submitterUid;
  final String submitterName;

  factory SuggestionItem.fromMap(String id, Map<String, dynamic> map) {
    return SuggestionItem(
      id: id,
      parentNodeId: map['parentNodeId'] as String?,
      targetNodeId: map['targetNodeId'] as String?,
      suggestionType: SuggestionType.fromValue(map['suggestionType'] as String?),
      title: (map['title'] as String?) ?? '',
      details: (map['details'] as String?) ?? '',
      syllabusText: map['syllabusText'] as String?,
      status: (map['status'] as String?) ?? 'pending',
      submitterUid: (map['submitterUid'] as String?) ?? '',
      submitterName: (map['submitterName'] as String?) ?? 'Student',
    );
  }
}
