import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lpu_notes/app.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/interactive_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Load catalog outside testWidgets' FakeAsync zone so rootBundle I/O cannot deadlock.
  late CatalogRepository catalogRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
  });

  testWidgets('student adds a course from Home and opens its syllabus view',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // First-time empty My Courses shows intro + search
    expect(find.textContaining('Pin your semester courses'), findsOneWidget);

    // Add CSE306 straight from starter card
    await tester.tap(find.text('Add').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Returning view now opens straight to My Courses grid
    expect(find.text('My Courses'), findsOneWidget);
    expect(find.text('Open Syllabus →'), findsOneWidget);

    // Bookmark icon and "Open Syllabus →" should sit flush against the card's
    // right padding rather than leaving unused flex slack on the right.
    final cardFinder = find.ancestor(
      of: find.text('Open Syllabus →'),
      matching: find.byType(InteractiveCard),
    );
    final cardRect = tester.getRect(cardFinder);
    final openRect = tester.getRect(find.text('Open Syllabus →'));
    final bookmarkRect = tester.getRect(
      find.descendant(
        of: cardFinder,
        matching: find.byIcon(Icons.bookmark_remove_outlined),
      ),
    );
    expect(cardRect.right - openRect.right, closeTo(16.0, 2.0));
    expect(cardRect.right - bookmarkRect.right, lessThanOrEqualTo(32.0));

    // Open CSE306 course detail page -> shows pinned Syllabus card & PPTX
    await tester.tap(find.text('Open Syllabus →'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Open Syllabus'), findsOneWidget);
    expect(find.text('PPTX'), findsOneWidget);
    expect(GoRouter.optionURLReflectsImperativeAPIs, isTrue);
    final router = GoRouter.of(tester.element(find.text('Computer Networks')));
    expect(router.routeInformationProvider.value.uri.path, '/course/CSE306');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('Explore tab switches cleanly between By Code and Schools & Curricula',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(LpuNotesApp(key: UniqueKey(), deps: deps));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Explore').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Explore Courses & Curricula'), findsOneWidget);
    expect(find.text('By Code'), findsOneWidget);

    await tester.tap(find.text('Schools & Curricula'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Filter by CSE & IT school so CSE curricula appear right at the top
    await tester.tap(find.widgetWithText(FilterChip, 'CSE & IT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('B.Tech CSE — AI, ML & Data Science'), findsOneWidget);
    expect(find.textContaining('Add all'), findsWidgets);
    final exploreRouter = GoRouter.of(
      tester.element(find.text('Explore Courses & Curricula')),
    );
    expect(
      exploreRouter.routeInformationProvider.value.uri.toString(),
      '/explore?view=curricula',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
