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
  testWidgets('AnnouncementBanner renders latest unread and dismisses', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final announcementRepo = AnnouncementRepository(
      initialAnnouncements: const [
        AppAnnouncement(
          id: 'ann_cse',
          title: 'CSE101 Notes Live',
          body: '118 new CSE PDFs added.',
          kind: AnnouncementKind.materials,
        ),
      ],
    );
    await announcementRepo.loadActive();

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
          builder: (_, _) => const Scaffold(
            body: Column(
              children: [
                AnnouncementBanner(),
                Expanded(child: Center(child: Text('Body'))),
              ],
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      AppScope(
        deps: deps,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CSE101 Notes Live'), findsOneWidget);
    expect(find.text('118 new CSE PDFs added.'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss notification'));
    await tester.pumpAndSettle();

    expect(find.text('CSE101 Notes Live'), findsNothing);
    expect(announcementRepo.unreadCount, 0);
  });
}
