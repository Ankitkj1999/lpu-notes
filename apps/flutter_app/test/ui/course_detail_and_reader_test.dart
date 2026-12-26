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

  // Load catalog outside testWidgets' FakeAsync zone so rootBundle I/O cannot deadlock.
  late CatalogRepository catalogRepo;
  late EncryptedCacheService cacheService;
  late AppDependencies deps;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    catalogRepo = CatalogRepository();
    await catalogRepo.loadCatalog();
    cacheService = EncryptedCacheService(storage: _MemStorage());
    deps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: MaterialRepository(cacheService: cacheService),
      themeController: ThemeController(),
    );
  });

  testWidgets('CourseDetailScreen highlights Syllabus and filters by category',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _wrap(deps, const CourseDetailScreen(courseCode: 'CSE306')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('Open Syllabus'), findsOneWidget);
    expect(find.text('PPTX'), findsOneWidget);

    // Filter to Slides / PPT only
    await tester.tap(find.widgetWithText(FilterChip, 'Slides / PPT (1)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('OSI & TCP/IP Reference Model Lecture Slides'), findsOneWidget);
    expect(find.text('Mid-Term & End-Term Solved PYQs (2023–2025)'), findsNothing);

    // Filter to empty category -> scroll chip into view first since row scrolls horizontally
    final labChip = find.widgetWithText(FilterChip, 'Lab Manual');
    await tester.ensureVisible(labChip);
    await tester.pump();
    await tester.tap(labChip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('No Lab Manual uploaded yet'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('CourseDetailScreen toggles Add / In My Courses',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _wrap(deps, const CourseDetailScreen(courseCode: 'INT108')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Add to My Courses'), findsOneWidget);
    await tester.tap(find.text('Add to My Courses'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(deps.catalogRepository.isCourseSaved('INT108'), isTrue);
    expect(find.text('In My Courses'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PdfReaderScreen renders download card for PPTX office files',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // Pre-seed cache via runAsync so AES-GCM doesn't stall inside FakeAsync
    await tester.runAsync(() async {
      await cacheService.putEncryptedPdf(
        materialId: 'ppt_test_1',
        title: 'Week 2 Lecture Deck',
        courseCode: 'CSE306',
        sha256: 'demo_sha_ppt_test_1',
        plainPdfBytes: Uint8List.fromList([0x50, 0x4b, 0x03, 0x04]),
      );
    });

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
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Download PPTX'), findsOneWidget);
    expect(find.textContaining('PowerPoint & Word files'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PdfReaderScreen renders inline text view for Markdown notes',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.runAsync(() async {
      await cacheService.putEncryptedPdf(
        materialId: 'md_test_1',
        title: 'Quick Cheatsheet',
        courseCode: 'INT108',
        sha256: 'sha_md_1',
        plainPdfBytes: Uint8List.fromList(utf8.encode('Python list comprehension')),
      );
    });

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
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Python list comprehension'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('UploadScreen pre-fills course code and shows matched course title',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      _wrap(
        deps,
        const UploadScreen(initialCourseCode: 'cse306', initialType: 'syllabus'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Contribute Study Material'), findsOneWidget);
    expect(find.textContaining('Matched: Computer Networks'), findsOneWidget);
    expect(find.text('Pick PDF, PPT, DOC, TXT or Image'), findsOneWidget);
    expect(find.text('Folder / Unit (optional)'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('CourseDetailScreen groups unit and custom folders when present',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final folderedRepo = _FolderedTestMaterialRepository(
      cacheService: cacheService,
    );
    final folderDeps = AppDependencies(
      authRepository: AuthRepository(),
      catalogRepository: catalogRepo,
      materialRepository: folderedRepo,
      themeController: ThemeController(),
    );

    await tester.pumpWidget(
      _wrap(folderDeps, const CourseDetailScreen(courseCode: 'CSE101')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Unit 1 · Basics of C'), findsOneWidget);
    expect(find.text('Unit 2 · Control Flow'), findsOneWidget);
    expect(find.text('Faculty Extra Notes'), findsOneWidget);
    expect(find.text('Expand all'), findsNothing);
    expect(find.text('Collapse all'), findsOneWidget);
    expect(find.text('Lecture 1'), findsOneWidget);
    expect(find.text('Faculty Deck'), findsOneWidget);

    await tester.tap(find.text('Collapse all'));
    await tester.pump();
    expect(find.text('Lecture 1'), findsNothing);
    expect(find.text('Expand all'), findsOneWidget);

    await tester.tap(find.text('Expand all'));
    await tester.pump();
    expect(find.text('Lecture 1'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _FolderedTestMaterialRepository extends MaterialRepository {
  _FolderedTestMaterialRepository({super.cacheService});

  @override
  Future<List<MaterialItem>> listPublishedForCourse(String courseCode) async {
    return const [
      MaterialItem(
        id: 'f1',
        courseCode: 'CSE101',
        title: 'Lecture 1',
        type: StudyMaterialType.notes,
        unit: 1,
        unitTitle: 'Basics of C',
        r2Key: 'published/CSE101/f1.pdf',
        sha256: '1',
        sizeBytes: 1024,
        pageCount: 2,
        status: MaterialStatus.published,
        uploaderUid: 'u1',
        uploaderName: 'Seed',
      ),
      MaterialItem(
        id: 'f2',
        courseCode: 'CSE101',
        title: 'Loops Summary',
        type: StudyMaterialType.notes,
        unit: 2,
        unitTitle: 'Control Flow',
        r2Key: 'published/CSE101/f2.pdf',
        sha256: '2',
        sizeBytes: 1024,
        pageCount: 2,
        status: MaterialStatus.published,
        uploaderUid: 'u1',
        uploaderName: 'Seed',
      ),
      MaterialItem(
        id: 'f3',
        courseCode: 'CSE101',
        title: 'Faculty Deck',
        type: StudyMaterialType.notes,
        folder: 'Faculty Extra Notes',
        r2Key: 'published/CSE101/f3.pdf',
        sha256: '3',
        sizeBytes: 1024,
        pageCount: 2,
        status: MaterialStatus.published,
        uploaderUid: 'u1',
        uploaderName: 'Faculty',
      ),
    ];
  }
}
