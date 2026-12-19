import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/auth_repository.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/data/repositories/material_repository.dart';
import 'package:lpu_notes/data/services/cache_storage_adapter.dart';
import 'package:lpu_notes/data/services/encrypted_cache_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/features/course/views/course_detail_screen.dart';
import 'package:lpu_notes/ui/features/reader/views/pdf_reader_screen.dart';
import 'package:lpu_notes/ui/features/upload/views/upload_screen.dart';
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

Future<AppDependencies> _makeDeps() async {
  SharedPreferences.setMockInitialValues({});
  final catalog = CatalogRepository();
  await catalog.loadCatalog();
  return AppDependencies(
    authRepository: AuthRepository(),
    catalogRepository: catalog,
    materialRepository: MaterialRepository(
      cacheService: EncryptedCacheService(storage: _MemStorage()),
    ),
    themeController: ThemeController(),
  );
}

Widget _wrap(AppDependencies deps, Widget child) {
  return AppScope(
    deps: deps,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('CourseDetailScreen highlights Syllabus and filters by category',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final deps = await _makeDeps();
    await tester.pumpWidget(
      _wrap(deps, const CourseDetailScreen(courseCode: 'CSE306')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Open Syllabus'), findsOneWidget);
    expect(find.text('PPTX'), findsOneWidget);

    // Filter to Slides / PPT only
    await tester.tap(find.widgetWithText(FilterChip, 'Slides / PPT (1)'));
    await tester.pumpAndSettle();
    expect(find.text('OSI & TCP/IP Reference Model Lecture Slides'), findsOneWidget);
    expect(find.text('Mid-Term & End-Term Solved PYQs (2023–2025)'), findsNothing);

    // Filter to empty category -> shows helpful upload CTA
    await tester.tap(find.widgetWithText(FilterChip, 'Lab Manual'));
    await tester.pumpAndSettle();
    expect(find.text('No Lab Manual uploaded yet'), findsOneWidget);
  });

  testWidgets('CourseDetailScreen toggles Add / In My Courses',
      (WidgetTester tester) async {
    final deps = await _makeDeps();
    await tester.pumpWidget(
      _wrap(deps, const CourseDetailScreen(courseCode: 'INT108')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add to My Courses'), findsOneWidget);
    await tester.tap(find.text('Add to My Courses'));
    await tester.pumpAndSettle();

    expect(deps.catalogRepository.isCourseSaved('INT108'), isTrue);
    expect(find.text('In My Courses'), findsOneWidget);
  });

  testWidgets('PdfReaderScreen renders download card for PPTX office files',
      (WidgetTester tester) async {
    final deps = await _makeDeps();
    const ppt = MaterialItem(
      id: 'ppt_test_1',
      courseCode: 'CSE306',
      title: 'Week 2 Lecture Deck',
      type: StudyMaterialType.ppt,
      format: MaterialFormat.office,
      mimeType:
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      fileExt: 'pptx',
      r2Key: 'demo/week2.pptx',
      sha256: 'demo_sha_ppt_test_1',
      sizeBytes: 2450000,
      pageCount: 0,
      status: MaterialStatus.published,
      uploaderUid: 'u1',
      uploaderName: 'Faculty',
    );

    await tester.pumpWidget(
      _wrap(
        deps,
        const PdfReaderScreen(materialId: 'ppt_test_1', initialItem: ppt),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Download PPTX'), findsOneWidget);
    expect(find.textContaining('PowerPoint & Word files'), findsOneWidget);
  });

  testWidgets('PdfReaderScreen renders inline text view for Markdown notes',
      (WidgetTester tester) async {
    final deps = await _makeDeps();
    final cache = deps.materialRepository.cacheService;
    await cache.putEncryptedPdf(
      materialId: 'md_test_1',
      title: 'Quick Cheatsheet',
      courseCode: 'INT108',
      sha256: 'sha_md_1',
      plainPdfBytes: Uint8List.fromList(utf8.encode('Python list comprehension')),
    );

    const md = MaterialItem(
      id: 'md_test_1',
      courseCode: 'INT108',
      title: 'Quick Cheatsheet',
      type: StudyMaterialType.cheatsheet,
      format: MaterialFormat.text,
      mimeType: 'text/markdown; charset=utf-8',
      fileExt: 'md',
      r2Key: 'demo/quick.md',
      sha256: 'sha_md_1',
      sizeBytes: 25,
      pageCount: 1,
      status: MaterialStatus.published,
      uploaderUid: 'u1',
      uploaderName: 'Rohan',
    );

    await tester.pumpWidget(
      _wrap(
        deps,
        const PdfReaderScreen(materialId: 'md_test_1', initialItem: md),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Python list comprehension'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('UploadScreen pre-fills course code and shows matched course title',
      (WidgetTester tester) async {
    final deps = await _makeDeps();
    await tester.pumpWidget(
      _wrap(
        deps,
        const UploadScreen(initialCourseCode: 'cse306', initialType: 'syllabus'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contribute Study Material'), findsOneWidget);
    expect(find.textContaining('Matched: Computer Networks'), findsOneWidget);
    expect(find.text('Pick PDF, PPT, DOC, TXT or Image'), findsOneWidget);
  });
}
