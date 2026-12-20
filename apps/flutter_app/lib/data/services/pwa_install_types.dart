enum WebAppPlatform { android, ios, desktop }

enum AppInstallActionKind {
  none,
  playStore,
  installPwa,
  iosHomeScreenGuide,
}

/// Chooses a single primary install/download action per platform so Android
/// users see Google Play instead of competing native + PWA prompts.
AppInstallActionKind resolveInstallAction({
  required bool isWeb,
  required bool isStandalone,
  required WebAppPlatform platform,
  required bool canPromptInstall,
}) {
  if (!isWeb || isStandalone) {
    return AppInstallActionKind.none;
  }
  return switch (platform) {
    WebAppPlatform.android => AppInstallActionKind.playStore,
    WebAppPlatform.ios => AppInstallActionKind.iosHomeScreenGuide,
    WebAppPlatform.desktop => canPromptInstall
        ? AppInstallActionKind.installPwa
        : AppInstallActionKind.none,
  };
}

/// Abstraction over the web PWA install / platform bridge so UI widgets remain
/// easily testable without a live browser.
abstract class PwaInstallClient {
  bool get isWeb;
  bool get isStandalone;
  bool get canInstall;
  WebAppPlatform get platform;

  Future<bool> promptInstall();
  bool openExternalUrl(String url);

  /// Subscribes to install-availability changes; returns an unsubscribe callback.
  void Function() subscribe(void Function() onChange);
}
