import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/app.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/auth_service.dart';
import 'package:lpu_notes/data/services/cache_storage_adapter.dart';
import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:lpu_notes/domain/models/app_user.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryTestCacheStorage implements CacheStorageAdapter {
  final Map<String, Uint8List> _store = {};

  @override
  Future<bool> clearAll() async {
    _store.clear();
    return true;
  }

  @override
  Future<bool> deleteBytes(String key) async {
    _store.remove(key);
    return true;
  }

  @override
  Future<Uint8List?> readBytes(String key) async => _store[key];

  @override
  Future<bool> writeBytes(String key, Uint8List bytes) async {
    _store[key] = bytes;
    return true;
  }
}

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

  late CatalogRepository catalogRepo;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
  });

  Future<Finder> scrollToFooterLink(WidgetTester tester, String label) async {
    final link = find.descendant(
      of: find.byType(AppFooter),
      matching: find.text(label),
    );
    final verticalScrollable = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      link,
      400,
      scrollable: verticalScrollable,
    );
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    return link;
  }

  testWidgets('footer navigates cleanly to About, Privacy Policy, and Terms of Use',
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

    try {
      await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
      await tester.pumpAndSettle();

      final aboutLink = await scrollToFooterLink(tester, 'About');
      await tester.tap(aboutLink);
      await tester.pumpAndSettle();
      expect(find.textContaining('ABOUT LPU NOTES'), findsOneWidget);
      expect(find.text('appatankit@gmail.com'), findsWidgets);

      final privacyLink = await scrollToFooterLink(tester, 'Privacy Policy');
      await tester.tap(privacyLink);
      await tester.pumpAndSettle();
      expect(find.textContaining('PRIVACY POLICY'), findsOneWidget);
      expect(find.textContaining('Firebase Analytics'), findsWidgets);

      final termsLink = await scrollToFooterLink(tester, 'Terms of Use');
      await tester.tap(termsLink);
      await tester.pumpAndSettle();
      expect(find.textContaining('TERMS OF USE'), findsOneWidget);

      final backToExplore = find.text('Back to Explore');
      await tester.ensureVisible(backToExplore);
      await tester.pumpAndSettle();
      await tester.tap(backToExplore);
      await tester.pumpAndSettle();
      expect(find.text('Explore Courses & Curricula'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets('Account menu opens Profile screen, /delete-account, and deletes account',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});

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
      materialRepository: MaterialRepository(
        cacheService: EncryptedCacheService(
          storage: _InMemoryTestCacheStorage(),
        ),
      ),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Open Profile from the top-right Account menu
    await tester.tap(find.text('Ankit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Profile & Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Student Profile'), findsOneWidget);
    expect(find.text('Ankit Kumar'), findsOneWidget);
    expect(find.text('LPU Verified Email'), findsOneWidget);

    // Check Data Deletion Details page and return to Profile
    final deletionDetails = find.text('Data Deletion Details');
    await tester.ensureVisible(deletionDetails);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(deletionDetails);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.textContaining('ACCOUNT & DATA DELETION'), findsOneWidget);

    await tester.tap(find.text('Go to Profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Student Profile'), findsOneWidget);

    final deleteBtn = find.text('Delete account & data');
    await tester.ensureVisible(deleteBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(deleteBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Delete account & data?'), findsOneWidget);

    await tester.tap(find.text('Delete permanently'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fakeAuth.deleteCalled, isTrue);
    expect(authRepo.user.isGuest, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
