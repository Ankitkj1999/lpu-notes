import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:lpu_notes/data/services/analytics_service.dart';
import 'package:lpu_notes/domain/models/app_user.dart';
import 'package:lpu_notes/data/services/auth_service.dart';

class AuthRepository extends ChangeNotifier {
  AuthRepository({
    AuthService? authService,
    AnalyticsService? analyticsService,
  })  : _authService = authService ?? AuthService(),
        _analytics = analyticsService;

  final AuthService _authService;
  final AnalyticsService? _analytics;
  StreamSubscription<AppUser>? _sub;

  AppUser _user = AppUser.guest;
  AppUser get user => _user;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<void> start() async {
    await _authService.initialize();
    await _sub?.cancel();
    _sub = _authService.watchCurrentUser().listen(
      (u) {
        _user = u;
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  Future<bool> signInWithGoogle() async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final result = await _authService.signInWithGoogle();
      if (result != null) {
        // Update immediately so UI and auth gates react without waiting on
        // Firestore profile hydration, while avoiding overwriting a richer
        // profile if the auth stream already emitted it for the same uid.
        if (_user.isGuest || _user.uid != result.uid) {
          _user = result;
        }
        unawaited(_analytics?.logSignIn());
      }
      return result != null;
    } catch (e) {
      _errorMessage = 'Sign-in could not be completed: $e';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<String?> getIdToken({bool forceRefresh = false}) {
    return _authService.getIdToken(forceRefresh: forceRefresh);
  }

  Future<void> saveMyAcademicPath({
    String? programNodeId,
    String? schemeNodeId,
    int? semester,
  }) async {
    if (_user.isGuest) return;
    await _authService.updateAcademicPreferences(
      uid: _user.uid,
      programNodeId: programNodeId,
      schemeNodeId: schemeNodeId,
      semester: semester,
    );
  }

  Future<void> saveMyCourses(List<String> courseCodes) async {
    if (_user.isGuest) return;
    await _authService.updateAcademicPreferences(
      uid: _user.uid,
      savedCourseCodes: courseCodes,
    );
  }

  Future<void> signOut() async {
    await _authService.signOut();
    _user = AppUser.guest;
    notifyListeners();
  }

  Future<bool> deleteAccount() async {
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _authService.deleteAccount();
      _user = AppUser.guest;
      return true;
    } catch (e) {
      _errorMessage = 'Account deletion could not be completed: $e';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
