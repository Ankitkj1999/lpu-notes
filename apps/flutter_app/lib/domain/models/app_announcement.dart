enum AnnouncementKind {
  materials('materials', 'New Materials'),
  update('update', 'App Update'),
  feedback('feedback', 'Feedback'),
  info('info', 'Notice');

  const AnnouncementKind(this.value, this.label);
  final String value;
  final String label;

  static AnnouncementKind fromValue(String? raw) {
    return AnnouncementKind.values.firstWhere(
      (k) => k.value == raw,
      orElse: () => AnnouncementKind.info,
    );
  }
}

class AppAnnouncement {
  const AppAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    this.kind = AnnouncementKind.info,
    this.actionLabel,
    this.actionRoute,
    this.isActive = true,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final AnnouncementKind kind;
  final String? actionLabel;
  final String? actionRoute;
  final bool isActive;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasAction =>
      (actionLabel?.trim().isNotEmpty ?? false) &&
      (actionRoute?.trim().isNotEmpty ?? false);

  factory AppAnnouncement.fromMap(String id, Map<String, dynamic> map) {
    return AppAnnouncement(
      id: id,
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      kind: AnnouncementKind.fromValue(map['kind'] as String?),
      actionLabel: map['actionLabel'] as String?,
      actionRoute: map['actionRoute'] as String?,
      isActive: (map['isActive'] as bool?) ?? true,
      createdBy: map['createdBy'] as String?,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'body': body,
        'kind': kind.value,
        'actionLabel': actionLabel,
        'actionRoute': actionRoute,
        'isActive': isActive,
        if (createdBy != null) 'createdBy': createdBy,
      };

  static DateTime? _parseDate(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    if (raw != null) {
      try {
        return (raw as dynamic).toDate() as DateTime?;
      } catch (_) {}
    }
    return null;
  }
}
