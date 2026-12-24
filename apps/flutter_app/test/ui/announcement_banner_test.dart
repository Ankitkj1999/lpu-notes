import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lpu_notes/data/repositories/announcement_repository.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/domain/models/app_announcement.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/announcement_widgets.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AnnouncementRepository> buildRepo() async {
    SharedPreferences.setMockInitialValues({});
    final announcementRepo = AnnouncementRepository(
      initialAnnouncements: [
        AppAnnouncement(
          id: 'ann_cse',
          title: 'CSE101 Notes Live',
          body: '118 new CSE PDFs added.',
          kind: AnnouncementKind.materials,
          actionLabel: 'Open CSE101',
          actionRoute: '/course/CSE101',
          createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ],
    );
    await announcementRepo.loadActive();
    return announcementRepo;
  }

  Widget buildTestApp(AnnouncementRepository announcementRepo) {
    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: CatalogRepository(),
      materialRepository: MaterialRepository(),
      announcementRepository: announcementRepo,
      themeController: ThemeController(),
    );

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            appBar: AppBar(
              title: const Text('LPU Notes'),
              actions: const [NotificationsBellButton()],
            ),
            body: const Column(
              children: [
                AnnouncementBanner(),
                Expanded(child: Center(child: Text('Body'))),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/course/:code',
          builder: (_, state) => Scaffold(
            body: Text('Course ${state.pathParameters['code']}'),
          ),
        ),
      ],
    );

    return AppScope(
      deps: deps,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        routerConfig: router,
      ),
    );
  }

  testWidgets('AnnouncementBanner renders latest unread and dismisses', (
    tester,
  ) async {
    final announcementRepo = await buildRepo();
    await tester.pumpWidget(buildTestApp(announcementRepo));
    await tester.pumpAndSettle();

    expect(find.text('CSE101 Notes Live'), findsOneWidget);
    expect(find.text('118 new CSE PDFs added.'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss notification'));
    await tester.pumpAndSettle();

    expect(find.text('CSE101 Notes Live'), findsNothing);
    expect(announcementRepo.unreadCount, 0);
  });

  testWidgets('Notifications opens right sidebar on desktop screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final announcementRepo = await buildRepo();
    await tester.pumpWidget(buildTestApp(announcementRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notifications (1 unread)'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('notifications_sidebar_panel')), findsOneWidget);
    expect(find.byKey(const Key('notifications_bottom_sheet')), findsNothing);
    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('New Materials'), findsOneWidget);

    await tester.tap(find.byTooltip('Close notifications'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('notifications_sidebar_panel')), findsNothing);
  });

  testWidgets('Notifications opens bottom sheet on narrow mobile screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final announcementRepo = await buildRepo();
    await tester.pumpWidget(buildTestApp(announcementRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notifications (1 unread)'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('notifications_bottom_sheet')), findsOneWidget);
    expect(find.byKey(const Key('notifications_sidebar_panel')), findsNothing);
  });
}
