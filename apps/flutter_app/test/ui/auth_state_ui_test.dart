import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/app.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/auth_service.dart';
import 'package:lpu_notes/domain/models/app_user.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedStreamAuthService extends AuthService {
  final StreamController<AppUser> controller =
      StreamController<AppUser>.broadcast();

  @override
  Future<void> initialize() async {}

  @override
  Stream<AppUser> watchCurrentUser() => controller.stream;

  @override
  Future<AppUser?> signInWithGoogle() async {
    return const AppUser(
      uid: 'u_google_1',
      email: 'ankit@lpu.in',
      displayName: 'Ankit Kumar',
      isLpuVerified: true,
      role: UserRole.student,
    );
  }

  Future<void> dispose() => controller.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CatalogRepository catalogRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
  });

  testWidgets(
    'AppBar Sign In button immediately updates to profile chip on Google sign-in and merges remote courses when stream hydrates',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final fakeAuth = _DelayedStreamAuthService();
      addTearDown(fakeAuth.dispose);

      final authRepo = AuthRepository(authService: fakeAuth);
      addTearDown(authRepo.dispose);
      await authRepo.start();
      fakeAuth.controller.add(AppUser.guest);
      await Future<void>.delayed(Duration.zero);

      final deps = AppDependencies(
        authRepository: authRepo,
        catalogRepository: catalogRepo,
        materialRepository: MaterialRepository(),
        themeController: ThemeController(),
      );

      await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Sign In'), findsOneWidget);

      final navigatorContext = tester.element(find.text('Sign In'));
      final gateFuture = ensureAuthenticated(
        navigatorContext,
        actionLabel: 'sync & unlock full notes',
        forceGateForTest: true,
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.tap(find.text('Continue with Google'));
      await tester.pumpAndSettle();

      expect(await gateFuture, isTrue);
      // Sign In button is immediately replaced by the profile chip even before
      // Firestore emits the hydrated profile snapshot on watchCurrentUser().
      expect(find.text('Sign In'), findsNothing);
      expect(find.text('Ankit'), findsOneWidget);

      // Subsequent Firestore profile emission merges savedCourseCodes.
      fakeAuth.controller.add(
        const AppUser(
          uid: 'u_google_1',
          email: 'ankit@lpu.in',
          displayName: 'Ankit Kumar',
          isLpuVerified: true,
          role: UserRole.student,
          savedCourseCodes: ['CSE306'],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(catalogRepo.isCourseSaved('CSE306'), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
