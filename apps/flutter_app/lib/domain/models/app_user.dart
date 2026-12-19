enum UserRole {
  guest('guest'),
  student('student'),
  moderator('moderator'),
  admin('admin');

  const UserRole(this.value);
  final String value;

  bool get canReadRestricted => this != UserRole.guest;
  bool get canUpload => this != UserRole.guest;
  bool get canModerate => this == UserRole.moderator || this == UserRole.admin;
  bool get isAdmin => this == UserRole.admin;

  static UserRole fromValue(String? raw) {
    return UserRole.values.firstWhere(
      (r) => r.value == raw,
      orElse: () => UserRole.student,
    );
  }
}

class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.role,
    this.photoUrl,
    this.isLpuVerified = false,
    this.savedCourseCodes = const <String>[],
    this.programNodeId,
    this.schemeNodeId,
    this.semester,
    this.graduationYear,
    this.isAlumni = false,
  });

  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final String? photoUrl;
  final bool isLpuVerified;
  final List<String> savedCourseCodes;

  // Academic & extensibility fields
  final String? programNodeId;
  final String? schemeNodeId;
  final int? semester;
  final int? graduationYear;
  final bool isAlumni;

  static const AppUser guest = AppUser(
    uid: 'guest',
    email: '',
    displayName: 'Guest Explorer',
    role: UserRole.guest,
  );

  bool get isGuest => role == UserRole.guest;

  /// Masked identifier used for reader screen deterrence watermark.
  String get watermarkLabel {
    if (isGuest) return 'LPU Notes Preview';
    final parts = email.split('@');
    final prefix = parts.isNotEmpty && parts.first.length >= 3
        ? '${parts.first.substring(0, 3)}***'
        : '***';
    final domain = parts.length > 1 ? parts[1] : 'lpu';
    final uidTag = uid.length >= 6 ? uid.substring(0, 6) : uid;
    return '$prefix@$domain · $uidTag';
  }

  factory AppUser.fromMap(Map<String, dynamic> map) {
    final rawSaved = map['savedCourseCodes'];
    return AppUser(
      uid: (map['uid'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'LPU Student',
      role: UserRole.fromValue(map['role'] as String?),
      photoUrl: map['photoUrl'] as String?,
      isLpuVerified: (map['isLpuVerified'] as bool?) ?? false,
      savedCourseCodes: rawSaved is List
          ? rawSaved.map((e) => e.toString().trim().toUpperCase()).toList()
          : const <String>[],
      programNodeId: map['programNodeId'] as String?,
      schemeNodeId: map['schemeNodeId'] as String?,
      semester: (map['semester'] as num?)?.toInt(),
      graduationYear: (map['graduationYear'] as num?)?.toInt(),
      isAlumni: (map['isAlumni'] as bool?) ?? false,
    );
  }
}
