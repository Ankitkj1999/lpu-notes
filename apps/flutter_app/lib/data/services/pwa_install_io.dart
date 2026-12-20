import 'pwa_install_types.dart';

class PlatformPwaInstallClient implements PwaInstallClient {
  const PlatformPwaInstallClient();

  @override
  bool get isWeb => false;

  @override
  bool get isStandalone => true;

  @override
  bool get canInstall => false;

  @override
  WebAppPlatform get platform => WebAppPlatform.desktop;

  @override
  Future<bool> promptInstall() async => false;

  @override
  bool openExternalUrl(String url) => false;

  @override
  void Function() subscribe(void Function() onChange) => () {};
}
