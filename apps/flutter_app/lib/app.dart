import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'ui/core/router/app_router.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/widgets/app_dependencies.dart';

class LpuNotesApp extends StatefulWidget {
  const LpuNotesApp({super.key, required this.deps});

  final AppDependencies deps;

  @override
  State<LpuNotesApp> createState() => _LpuNotesAppState();
}

class _LpuNotesAppState extends State<LpuNotesApp> {
  late final GoRouter _router = buildAppRouter(widget.deps);
  String? _lastMergedUid;
  bool _mergedRemoteCourses = false;

  @override
  void initState() {
    super.initState();
    widget.deps.authRepository.addListener(_syncSavedCourses);
    _router.routerDelegate.addListener(_trackRouteView);
    _syncSavedCourses();
    _trackRouteView();
  }

  void _trackRouteView() {
    final uri = _router.routeInformationProvider.value.uri;
    unawaited(widget.deps.analyticsService.logRoute(uri));
  }

  void _syncSavedCourses() {
    final user = widget.deps.authRepository.user;
    if (user.isGuest) {
      _lastMergedUid = null;
      _mergedRemoteCourses = false;
      return;
    }
    if (_lastMergedUid != user.uid ||
        (!_mergedRemoteCourses && user.savedCourseCodes.isNotEmpty)) {
      _lastMergedUid = user.uid;
      if (user.savedCourseCodes.isNotEmpty) {
        _mergedRemoteCourses = true;
      }
      widget.deps.catalogRepository.mergeRemoteSavedCourses(
        user.savedCourseCodes,
      );
    }
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_trackRouteView);
    widget.deps.authRepository.removeListener(_syncSavedCourses);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      deps: widget.deps,
      child: ListenableBuilder(
        listenable: widget.deps.themeController,
        builder: (context, _) {
          return MaterialApp.router(
            title: 'LPU Notes',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: widget.deps.themeController.mode,
            routerConfig: _router,
          );
        },
      ),
    );
  }
}
