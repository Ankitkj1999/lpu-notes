import 'dart:io';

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

  late CatalogRepository catalogRepo;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
  });

  Finder verticalExplorerScrollable() => find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );

  testWidgets('clicking folder card updates ExplorerScreen view in-place',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pumpAndSettle();

    final scse = find.text('School of Computer Science & Engineering');
    await tester.scrollUntilVisible(
      scse,
      300,
      scrollable: verticalExplorerScrollable(),
    );
    await tester.pumpAndSettle();
    expect(scse, findsOneWidget);

    await tester.tap(scse);
    await tester.pumpAndSettle();

    expect(find.text('B.Tech Computer Science & Engineering'), findsOneWidget);

    await tester.tap(find.text('B.Tech Computer Science & Engineering'));
    await tester.pumpAndSettle();

    expect(find.text('2025 Curriculum Scheme'), findsOneWidget);

    await tester.tap(find.text('LPU'));
    await tester.pumpAndSettle();

    final seee = find.text('School of Electronics & Electrical Engineering');
    await tester.scrollUntilVisible(
      seee,
      300,
      scrollable: verticalExplorerScrollable(),
    );
    await tester.pumpAndSettle();
    expect(seee, findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('hero featured CTA jumps directly to CSE306 syllabus view',
      (WidgetTester tester) async {
    stderr.writeln('HERO_TEST: start');
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    stderr.writeln('HERO_TEST: pumping root');
    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 4),
    );
    stderr.writeln('HERO_TEST: pumped root');

    await tester.tap(find.textContaining('Preview'));
    stderr.writeln('HERO_TEST: tapped preview');
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 4),
    );
    stderr.writeln('HERO_TEST: settled cse306');

    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Course Syllabus'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
