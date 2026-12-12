import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/app.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> runA11yAudit(
    WidgetTester tester, {
    required bool dark,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();

    final themeController = ThemeController();
    if (dark) {
      themeController.cycleMode(); // -> light
      themeController.cycleMode(); // -> dark
    } else {
      themeController.cycleMode(); // -> light
    }

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: themeController,
    );

    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(LpuNotesApp(deps: deps));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.tap(find.text('About').first);
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    } finally {
      handle.dispose();
    }
  }

  testWidgets('meets WCAG contrast and tap-target guidelines in Light mode',
      (WidgetTester tester) async {
    await runA11yAudit(tester, dark: false);
  });

  testWidgets('meets WCAG contrast and tap-target guidelines in Dark mode',
      (WidgetTester tester) async {
    await runA11yAudit(tester, dark: true);
  });
}
