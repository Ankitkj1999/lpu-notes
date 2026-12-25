class AppConfig {
  const AppConfig._();

  static const String firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
  );
  static const String firebaseAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
  );
  static const String firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const String firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const String firebaseAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
  );
  static const String firebaseMeasurementId = String.fromEnvironment(
    'FIREBASE_MEASUREMENT_ID',
  );
  static const String workerBaseUrl = String.fromEnvironment(
    'WORKER_BASE_URL',
  );
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  /// When true, guests can inspect metadata/syllabi freely and are prompted to
  /// sign in with Google when opening PDFs, pinning offline, or contributing.
  static const bool requireAuthToRead = bool.fromEnvironment(
    'REQUIRE_AUTH_TO_READ',
    defaultValue: true,
  );

  static const int maxUploadPdfBytes = 25 * 1024 * 1024; // 25 MiB
  static const int defaultCacheQuotaMb = 300;
  static const String androidPackageName = 'com.lpunotes.lpu_notes';
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=$androidPackageName';

  static bool get isFirebaseConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  static bool get isWorkerConfigured => workerBaseUrl.isNotEmpty;

  static String get normalizedWorkerUrl =>
      workerBaseUrl.replaceAll(RegExp(r'/+$'), '');
}
