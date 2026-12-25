import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/analytics_service.dart';
import 'package:lpu_notes/data/services/cache_storage_adapter.dart';
import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/features/course/views/course_detail_screen.dart';
import 'package:lpu_notes/ui/features/explorer/views/explorer_screen.dart';
import 'package:lpu_notes/ui/features/reader/view_models/reader_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemStorage implements CacheStorageAdapter {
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

class _FakeSink implements AnalyticsSink {
  final List<(String kind, String name, Map<String, Object>? params)> log = [];

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    log.add(('event', name, parameters));
  }

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
    Map<String, Object>? parameters,
  }) async {
    log.add(('screen', screenName, parameters));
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

  testWidgets(
    'CourseDetailScreen logs course_view, material_filter, and course_save',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      SharedPreferences.setMockInitialValues({});
      final sink = _FakeSink();
      final deps = AppDependencies(
        authRepository: AuthRepository(),
        catalogRepository: catalogRepo,
        materialRepository: MaterialRepository(
          cacheService: EncryptedCacheService(storage: _MemStorage()),
        ),
        analyticsService: AnalyticsService(sink: sink, enabled: true),
        themeController: ThemeController(),
      );

      await tester.pumpWidget(
        AppScope(
          deps: deps,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(body: CourseDetailScreen(courseCode: 'CSE306')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        sink.log.any((e) => e.$2 == 'course_view' && e.$3?['course_code'] == 'CSE306'),
        isTrue,
      );

      await tester.tap(find.widgetWithText(FilterChip, 'Slides / PPT (1)'));
      await tester.pump();
      expect(
        sink.log.any(
          (e) =>
              e.$2 == 'material_filter' &&
              e.$3?['course_code'] == 'CSE306' &&
              e.$3?['filter_type'] == 'ppt',
        ),
        isTrue,
      );

      await tester.tap(find.text('Add to My Courses'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        sink.log.any(
          (e) => e.$2 == 'course_save' && e.$3?['course_code'] == 'CSE306',
        ),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('ExplorerScreen logs debounced search queries', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final sink = _FakeSink();
    final deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(
        cacheService: EncryptedCacheService(storage: _MemStorage()),
      ),
      analyticsService: AnalyticsService(sink: sink, enabled: true),
      themeController: ThemeController(),
    );

    await tester.pumpWidget(
      AppScope(
        deps: deps,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: ExplorerScreen()),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'CSE306');
    await tester.pump(const Duration(milliseconds: 900));

    final searchEvents = sink.log.where((e) => e.$2 == 'search').toList();
    expect(searchEvents.length, 1);
    expect(searchEvents.single.$3?['search_term'], 'CSE306');
    expect((searchEvents.single.$3?['result_count'] as int) >= 1, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('ReaderViewModel logs material_open and offline pin toggles', () async {
    final sink = _FakeSink();
    final cache = EncryptedCacheService(storage: _MemStorage());
    const item = MaterialItem(
      id: 'md_analytics_1',
      courseCode: 'INT108',
      title: 'Quick Cheatsheet',
      type: StudyMaterialType.cheatsheet,
      format: MaterialFormat.text,
      r2Key: 'demo/quick.md',
      sha256: 'sha_analytics_1',
      sizeBytes: 12,
      pageCount: 1,
      status: MaterialStatus.published,
      uploaderUid: 'u1',
      uploaderName: 'Student',
    );
    await cache.putEncryptedPdf(
      materialId: item.id,
      title: item.title,
      courseCode: item.courseCode,
      sha256: item.sha256,
      plainPdfBytes: Uint8List.fromList([65, 66, 67]),
    );

    final vm = ReaderViewModel(
      materialId: item.id,
      materialRepo: MaterialRepository(cacheService: cache),
      authRepo: AuthRepository(),
      analyticsService: AnalyticsService(sink: sink, enabled: true),
      initialItem: item,
    );
    await vm.loadDocument();
    await vm.togglePinOffline();
    await vm.togglePinOffline();
    vm.dispose();

    expect(sink.log.map((e) => e.$2), [
      'material_open',
      'material_pin_offline',
      'material_unpin_offline',
    ]);
  });
}
