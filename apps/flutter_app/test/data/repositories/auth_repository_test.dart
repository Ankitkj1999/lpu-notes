import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/services/auth_service.dart';
import 'package:lpu_notes/domain/models/app_user.dart';

class _FakeAuthService extends AuthService {
  final StreamController<AppUser> controller =
      StreamController<AppUser>.broadcast();

  AppUser? nextSignInResult;
  Future<AppUser?> Function()? onSignIn;

  @override
  Future<void> initialize() async {}

  @override
  Stream<AppUser> watchCurrentUser() => controller.stream;

  @override
  Future<AppUser?> signInWithGoogle() async {
    if (onSignIn != null) {
      return onSignIn!();
    }
    return nextSignInResult;
  }

  Future<void> dispose() => controller.close();
}

void main() {
  group('AuthRepository', () {
    test(
      'signInWithGoogle updates user immediately before Firestore stream emits',
      () async {
        final fakeService = _FakeAuthService();
        addTearDown(fakeService.dispose);

        const signedInUser = AppUser(
          uid: 'u1',
          email: 'ankit@lpu.in',
          displayName: 'Ankit Kumar',
          isLpuVerified: true,
          role: UserRole.student,
        );
        fakeService.nextSignInResult = signedInUser;

        final repo = AuthRepository(authService: fakeService);
        addTearDown(repo.dispose);
        await repo.start();
        fakeService.controller.add(AppUser.guest);
        await Future<void>.delayed(Duration.zero);

        expect(repo.user.isGuest, isTrue);

        var notifications = 0;
        repo.addListener(() => notifications++);

        final ok = await repo.signInWithGoogle();

        expect(ok, isTrue);
        expect(repo.user.isGuest, isFalse);
        expect(repo.user.uid, 'u1');
        expect(repo.user.displayName, 'Ankit Kumar');
        expect(repo.isBusy, isFalse);
        expect(notifications, greaterThanOrEqualTo(2));

        // Later Firestore hydration enriches role & savedCourseCodes.
        fakeService.controller.add(
          const AppUser(
            uid: 'u1',
            email: 'ankit@lpu.in',
            displayName: 'Ankit Kumar',
            isLpuVerified: true,
            role: UserRole.moderator,
            savedCourseCodes: ['CSE306'],
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(repo.user.role, UserRole.moderator);
        expect(repo.user.savedCourseCodes, ['CSE306']);
      },
    );

    test(
      'signInWithGoogle preserves richer stream profile if emitted before return',
      () async {
        final fakeService = _FakeAuthService();
        addTearDown(fakeService.dispose);

        fakeService.onSignIn = () async {
          fakeService.controller.add(
            const AppUser(
              uid: 'u1',
              email: 'admin@lpu.in',
              displayName: 'Admin User',
              isLpuVerified: true,
              role: UserRole.admin,
              savedCourseCodes: ['INT108'],
            ),
          );
          await Future<void>.delayed(Duration.zero);
          return const AppUser(
            uid: 'u1',
            email: 'admin@lpu.in',
            displayName: 'Admin User',
            isLpuVerified: true,
            role: UserRole.student,
          );
        };

        final repo = AuthRepository(authService: fakeService);
        addTearDown(repo.dispose);
        await repo.start();

        final ok = await repo.signInWithGoogle();

        expect(ok, isTrue);
        expect(repo.user.role, UserRole.admin);
        expect(repo.user.savedCourseCodes, ['INT108']);
      },
    );

    test('stream errors do not revert an already signed-in user', () async {
      final fakeService = _FakeAuthService();
      addTearDown(fakeService.dispose);
      fakeService.nextSignInResult = const AppUser(
        uid: 'u2',
        email: 'user@gmail.com',
        displayName: 'Test Student',
        role: UserRole.student,
      );

      final repo = AuthRepository(authService: fakeService);
      addTearDown(repo.dispose);
      await repo.start();

      final ok = await repo.signInWithGoogle();
      expect(ok, isTrue);

      fakeService.controller.addError(StateError('Firestore offline'));
      await Future<void>.delayed(Duration.zero);

      expect(repo.user.isGuest, isFalse);
      expect(repo.user.uid, 'u2');
    });
  });
}
