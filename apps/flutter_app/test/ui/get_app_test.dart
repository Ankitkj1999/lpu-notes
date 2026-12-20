import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/data/services/pwa_install_types.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:lpu_notes/ui/core/widgets/get_app_button.dart';

class _FakePwaClient implements PwaInstallClient {
  _FakePwaClient({
    required this.isWeb,
    this.isStandalone = false,
    this.canInstall = false,
    this.platform = WebAppPlatform.desktop,
    this.promptResult = true,
    this.openResult = true,
  });

  @override
  final bool isWeb;

  @override
  bool isStandalone;

  @override
  bool canInstall;

  @override
  final WebAppPlatform platform;

  final bool promptResult;
  final bool openResult;

  int promptCalls = 0;
  final List<String> openedUrls = [];
  final List<void Function()> _listeners = [];

  void notify() {
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
  }

  @override
  Future<bool> promptInstall() async {
    promptCalls += 1;
    canInstall = false;
    if (promptResult) {
      isStandalone = true;
    }
    notify();
    return promptResult;
  }

  @override
  bool openExternalUrl(String url) {
    openedUrls.add(url);
    return openResult;
  }

  @override
  void Function() subscribe(void Function() onChange) {
    _listeners.add(onChange);
    return () => _listeners.remove(onChange);
  }
}

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Scaffold(body: child),
  );
}

void main() {
  test('resolveInstallAction picks one clear action per platform', () {
    // Native app and standalone PWA never show install prompts.
    expect(
      resolveInstallAction(
        isWeb: false,
        isStandalone: false,
        platform: WebAppPlatform.android,
        canPromptInstall: true,
      ),
      AppInstallActionKind.none,
    );
    expect(
      resolveInstallAction(
        isWeb: true,
        isStandalone: true,
        platform: WebAppPlatform.android,
        canPromptInstall: true,
      ),
      AppInstallActionKind.none,
    );

    // Android web always favors Google Play over PWA install.
    expect(
      resolveInstallAction(
        isWeb: true,
        isStandalone: false,
        platform: WebAppPlatform.android,
        canPromptInstall: true,
      ),
      AppInstallActionKind.playStore,
    );

    // iOS Safari always shows the two-step Home Screen guide.
    expect(
      resolveInstallAction(
        isWeb: true,
        isStandalone: false,
        platform: WebAppPlatform.ios,
        canPromptInstall: false,
      ),
      AppInstallActionKind.iosHomeScreenGuide,
    );

    // Desktop shows PWA install only when the browser exposes the prompt.
    expect(
      resolveInstallAction(
        isWeb: true,
        isStandalone: false,
        platform: WebAppPlatform.desktop,
        canPromptInstall: true,
      ),
      AppInstallActionKind.installPwa,
    );
    expect(
      resolveInstallAction(
        isWeb: true,
        isStandalone: false,
        platform: WebAppPlatform.desktop,
        canPromptInstall: false,
      ),
      AppInstallActionKind.none,
    );
  });

  testWidgets('Android web button opens Google Play URL and hides PWA prompt',
      (WidgetTester tester) async {
    final client = _FakePwaClient(
      isWeb: true,
      platform: WebAppPlatform.android,
      canInstall: true,
    );

    await tester.pumpWidget(_wrap(AppInstallActionButton(client: client)));
    expect(find.text('Get App'), findsOneWidget);
    expect(find.text('Install App'), findsNothing);

    await tester.tap(find.text('Get App'));
    await tester.pumpAndSettle();

    expect(client.openedUrls, [AppConfig.playStoreUrl]);
    expect(client.promptCalls, 0);
  });

  testWidgets('Play Store button falls back to copying link when blocked',
      (WidgetTester tester) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final client = _FakePwaClient(
      isWeb: true,
      platform: WebAppPlatform.android,
      openResult: false,
    );

    await tester.pumpWidget(_wrap(AppInstallActionButton(client: client)));
    await tester.tap(find.text('Get App'));
    await tester.pumpAndSettle();

    expect(copiedText, AppConfig.playStoreUrl);
    expect(find.text('Copied Google Play link for LPU Notes'), findsOneWidget);
  });

  testWidgets('Desktop web button reacts to beforeinstallprompt and hides after install',
      (WidgetTester tester) async {
    final client = _FakePwaClient(
      isWeb: true,
      platform: WebAppPlatform.desktop,
      canInstall: false,
    );

    await tester.pumpWidget(_wrap(AppInstallActionButton(client: client)));
    expect(find.text('Install App'), findsNothing);

    // Simulate late beforeinstallprompt event from browser.
    client.canInstall = true;
    client.notify();
    await tester.pump();
    expect(find.text('Install App'), findsOneWidget);

    await tester.tap(find.text('Install App'));
    await tester.pumpAndSettle();

    expect(client.promptCalls, 1);
    expect(find.text('Install App'), findsNothing);
    expect(find.text('LPU Notes added to your device!'), findsOneWidget);
  });

  testWidgets('Dismissed desktop PWA prompt does not show installed snackbar',
      (WidgetTester tester) async {
    final client = _FakePwaClient(
      isWeb: true,
      platform: WebAppPlatform.desktop,
      canInstall: true,
      promptResult: false,
    );

    await tester.pumpWidget(_wrap(AppInstallActionButton(client: client)));
    await tester.tap(find.text('Install App'));
    await tester.pumpAndSettle();

    expect(client.promptCalls, 1);
    expect(client.isStandalone, isFalse);
    expect(find.text('Install App'), findsNothing);
    expect(find.text('LPU Notes added to your device!'), findsNothing);
  });

  testWidgets('iOS web button opens two-step Add to Home Screen guide',
      (WidgetTester tester) async {
    final client = _FakePwaClient(
      isWeb: true,
      platform: WebAppPlatform.ios,
    );

    await tester.pumpWidget(_wrap(AppInstallActionButton(client: client)));
    expect(find.text('Add to Home'), findsOneWidget);

    await tester.tap(find.text('Add to Home'));
    await tester.pumpAndSettle();

    expect(find.text('Add LPU Notes to Home Screen'), findsOneWidget);
    expect(find.textContaining('Share button'), findsOneWidget);
    expect(find.textContaining('Add to Home Screen'), findsWidgets);

    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Add LPU Notes to Home Screen'), findsNothing);
  });

  testWidgets('AppFooter shows tailored links for Android, Desktop, Standalone, and Native',
      (WidgetTester tester) async {
    // 1. Android web: Android App only (no Install Web App)
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: AppFooter(
            availableWidth: 1024,
            pwaClient: _FakePwaClient(
              isWeb: true,
              platform: WebAppPlatform.android,
              canInstall: true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Android App'), findsOneWidget);
    expect(find.text('Install Web App'), findsNothing);
    expect(find.text(AppFooter.webAppHost), findsNothing);

    // 2. Desktop web (installable): both Android App and Install Web App
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: AppFooter(
            availableWidth: 1024,
            pwaClient: _FakePwaClient(
              isWeb: true,
              platform: WebAppPlatform.desktop,
              canInstall: true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Android App'), findsOneWidget);
    expect(find.text('Install Web App'), findsOneWidget);

    // 3. Standalone PWA: Android App only (no PWA install link)
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: AppFooter(
            availableWidth: 1024,
            pwaClient: _FakePwaClient(
              isWeb: true,
              isStandalone: true,
              platform: WebAppPlatform.desktop,
              canInstall: true,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Android App'), findsOneWidget);
    expect(find.text('Install Web App'), findsNothing);

    // 4. Native app: shows lpunotes.web.app, hides store/PWA links
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: AppFooter(
            availableWidth: 1024,
            pwaClient: _FakePwaClient(isWeb: false),
          ),
        ),
      ),
    );
    expect(find.text(AppFooter.webAppHost), findsOneWidget);
    expect(find.text('Android App'), findsNothing);
    expect(find.text('Install Web App'), findsNothing);
  });
}
