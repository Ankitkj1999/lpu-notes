import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'data/repositories/announcement_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/catalog_repository.dart';
import 'data/repositories/material_repository.dart';
import 'data/services/analytics_service.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/widgets/app_dependencies.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();

  if (AppConfig.isFirebaseConfigured) {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: AppConfig.firebaseApiKey,
        appId: AppConfig.firebaseAppId,
        messagingSenderId: AppConfig.firebaseMessagingSenderId,
        projectId: AppConfig.firebaseProjectId,
        authDomain: AppConfig.firebaseAuthDomain.isEmpty
            ? null
            : AppConfig.firebaseAuthDomain,
        measurementId: AppConfig.firebaseMeasurementId.isEmpty
            ? null
            : AppConfig.firebaseMeasurementId,
      ),
    );
  }

  final analyticsService = AnalyticsService();
  final authRepository = AuthRepository(analyticsService: analyticsService);
  final catalogRepository = CatalogRepository();
  final materialRepository = MaterialRepository();
  final announcementRepository = AnnouncementRepository();
  final themeController = ThemeController();

  await authRepository.start();
  await catalogRepository.loadCatalog();
  unawaited(announcementRepository.loadActive());

  final deps = AppDependencies(
    authRepository: authRepository,
    catalogRepository: catalogRepository,
    materialRepository: materialRepository,
    announcementRepository: announcementRepository,
    analyticsService: analyticsService,
    themeController: themeController,
  );

  runApp(LpuNotesApp(deps: deps));
}
