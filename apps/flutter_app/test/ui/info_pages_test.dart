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

  testWidgets('header navigates cleanly to About, Privacy Policy, and Terms of Use',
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

    expect(find.text('About').first, findsOneWidget);

    await tester.tap(find.text('About').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('ABOUT LPU NOTES'), findsOneWidget);
    expect(find.text('appatankit@gmail.com'), findsWidgets);

    await tester.tap(find.text('Privacy').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('PRIVACY POLICY'), findsOneWidget);

    await tester.tap(find.text('Terms').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('TERMS OF USE'), findsOneWidget);

    await tester.tap(find.text('Back to Explore'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Notes, unit syllabi'), findsOneWidget);
  });
}
