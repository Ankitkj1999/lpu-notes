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

  testWidgets('clicking folder card updates ExplorerScreen view in-place',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(deps: deps));
    await tester.pumpAndSettle();

    expect(find.text('School of Computer Science & Engineering'), findsOneWidget);

    await tester.tap(find.text('School of Computer Science & Engineering'));
    await tester.pumpAndSettle();

    expect(find.text('B.Tech Computer Science & Engineering'), findsOneWidget);

    await tester.tap(find.text('B.Tech Computer Science & Engineering'));
    await tester.pumpAndSettle();

    expect(find.text('2025 Curriculum Scheme'), findsOneWidget);

    await tester.tap(find.text('LPU'));
    await tester.pumpAndSettle();

    expect(find.text('School of Electronics & Electrical Engineering'), findsOneWidget);
  });
}
