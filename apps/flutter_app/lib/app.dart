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

  @override
  void dispose() {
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
