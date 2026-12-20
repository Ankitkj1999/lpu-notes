import 'dart:js_interop';

import 'pwa_install_types.dart';

@JS('lpuPwaBridge')
external _LpuPwaBridge? get _bridge;

extension type _LpuPwaBridge(JSObject _) implements JSObject {
  external JSBoolean isStandalone();
  external JSString getPlatform();
  external JSBoolean canInstall();
  external JSPromise<JSBoolean> promptInstall();
  external JSBoolean openUrl(JSString url);
  external void subscribe(JSFunction cb);
  external void unsubscribe(JSFunction cb);
}

class PlatformPwaInstallClient implements PwaInstallClient {
  const PlatformPwaInstallClient();

  @override
  bool get isWeb => true;

  @override
  bool get isStandalone => _bridge?.isStandalone().toDart ?? false;

  @override
  bool get canInstall => _bridge?.canInstall().toDart ?? false;

  @override
  WebAppPlatform get platform {
    final raw = _bridge?.getPlatform().toDart;
    return switch (raw) {
      'android' => WebAppPlatform.android,
      'ios' => WebAppPlatform.ios,
      _ => WebAppPlatform.desktop,
    };
  }

  @override
  Future<bool> promptInstall() async {
    final bridge = _bridge;
    if (bridge == null) return false;
    final res = await bridge.promptInstall().toDart;
    return res.toDart;
  }

  @override
  bool openExternalUrl(String url) {
    final bridge = _bridge;
    if (bridge == null) return false;
    return bridge.openUrl(url.toJS).toDart;
  }

  @override
  void Function() subscribe(void Function() onChange) {
    final bridge = _bridge;
    if (bridge == null) return () {};
    final jsCallback = onChange.toJS;
    bridge.subscribe(jsCallback);
    return () => bridge.unsubscribe(jsCallback);
  }
}
