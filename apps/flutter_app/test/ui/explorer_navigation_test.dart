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

  testWidgets('student adds a course from Home and opens its syllabus view',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pumpAndSettle();

    // First-time empty My Courses shows intro + search
    expect(find.textContaining('Pin your semester courses'), findsOneWidget);

    // Add CSE306 straight from starter card
    await tester.tap(find.text('Add').first);
    await tester.pumpAndSettle();

    // Returning view now opens straight to My Courses grid
    expect(find.text('My Courses'), findsOneWidget);
    expect(find.text('Open Syllabus →'), findsOneWidget);

    // Open CSE306 course detail page -> shows pinned Syllabus card & PPTX
    await tester.tap(find.text('Open Syllabus →'));
    await tester.pumpAndSettle();

    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Open Syllabus'), findsOneWidget);
    expect(find.text('PPTX'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Explore tab switches cleanly between By Code and Schools & Curricula',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explore').first);
    await tester.pumpAndSettle();

    expect(find.text('Explore Courses & Curricula'), findsOneWidget);
    expect(find.text('By Code'), findsOneWidget);

    await tester.tap(find.text('Schools & Curricula'));
    await tester.pumpAndSettle();

    expect(find.text('B.Tech Computer Science & Engineering'), findsOneWidget);
    expect(find.textContaining('Add all'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
