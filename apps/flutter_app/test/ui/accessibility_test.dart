import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/app.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _relativeLuminance(Color c) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(c.r) +
      0.7152 * linearize(c.g) +
      0.0722 * linearize(c.b);
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CatalogRepository catalogRepo;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
  });

  test('light and dark ColorSchemes meet WCAG 2.1 AA contrast ratios', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      final s = theme.colorScheme;
      expect(_contrastRatio(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(s.primary, s.surface), greaterThanOrEqualTo(4.5));
      expect(
        _contrastRatio(s.primary, s.surfaceContainerLowest),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(s.onPrimaryContainer, s.primaryContainer),
        greaterThanOrEqualTo(4.5),
      );
      expect(_contrastRatio(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
      expect(
        _contrastRatio(s.onSurfaceVariant, s.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(s.onSurface, s.surfaceContainerLowest),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  Future<void> runTapAndLabelAudit(
    WidgetTester tester, {
    required bool dark,
  }) async {
    stderr.writeln('A11Y_TEST(dark=$dark): start');
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});

    final themeController = ThemeController();
    if (dark) {
      themeController.cycleMode();
      themeController.cycleMode();
    } else {
      themeController.cycleMode();
    }

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: themeController,
    );

    final handle = tester.ensureSemantics();
    try {
      stderr.writeln('A11Y_TEST(dark=$dark): pumping root');
      await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 4),
      );
      stderr.writeln('A11Y_TEST(dark=$dark): checking root guidelines');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      stderr.writeln('A11Y_TEST(dark=$dark): tapping About');
      await tester.tap(find.text('About').first);
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 4),
      );
      stderr.writeln('A11Y_TEST(dark=$dark): checking About guidelines');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    } finally {
      handle.dispose();
    }
  }

  testWidgets('meets tap-target and label guidelines in Light mode',
      (WidgetTester tester) async {
    await runTapAndLabelAudit(tester, dark: false);
  });

  testWidgets('meets tap-target and label guidelines in Dark mode',
      (WidgetTester tester) async {
    await runTapAndLabelAudit(tester, dark: true);
  });
}
