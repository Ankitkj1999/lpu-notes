import 'package:flutter/material.dart';

import 'package:lpu_notes/data/repositories/announcement_repository.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';

class AppDependencies {
  AppDependencies({
    required this.authRepository,
    required this.catalogRepository,
    required this.materialRepository,
    required this.themeController,
    AnnouncementRepository? announcementRepository,
  }) : announcementRepository =
            announcementRepository ?? AnnouncementRepository();

  final AuthRepository authRepository;
  final CatalogRepository catalogRepository;
  final MaterialRepository materialRepository;
  final ThemeController themeController;
  final AnnouncementRepository announcementRepository;
}

class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.deps,
    required super.child,
  });

  final AppDependencies deps;

  static AppDependencies of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree');
    return scope!.deps;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => deps != oldWidget.deps;
}
