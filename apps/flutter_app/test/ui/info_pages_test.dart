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
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSignedInAuthService extends AuthService {
  _FakeSignedInAuthService(this._user);

  final AppUser _user;
  bool deleteCalled = false;

  @override
  Future<void> initialize() async {}

  @override
  Stream<AppUser> watchCurrentUser() => Stream.value(_user);

  @override
  Future<void> deleteAccount() async {
    deleteCalled = true;
  }
}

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

  testWidgets('Profile screen shows signed-in details and deletes account',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();

    final fakeAuth = _FakeSignedInAuthService(
      const AppUser(
        uid: 'u1',
        email: 'student@lpu.in',
        displayName: 'Ankit Kumar',
        isLpuVerified: true,
        role: UserRole.student,
      ),
    );
    final authRepo = AuthRepository(authService: fakeAuth);
    await authRepo.start();

    final deps = AppDependencies(
      authRepository: authRepo,
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Account').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('ACCOUNT & DATA DELETION'), findsOneWidget);

    await tester.tap(find.text('Go to Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Student Profile'), findsOneWidget);
    expect(find.text('Ankit Kumar'), findsOneWidget);
    expect(find.text('LPU Verified Email'), findsOneWidget);

    await tester.tap(find.text('Delete account & data'));
    await tester.pumpAndSettle();
    expect(find.text('Delete account & data?'), findsOneWidget);

    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();

    expect(fakeAuth.deleteCalled, isTrue);
    expect(authRepo.user.isGuest, isTrue);
  });
}
