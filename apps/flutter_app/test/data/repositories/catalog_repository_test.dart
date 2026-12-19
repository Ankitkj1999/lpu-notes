import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CatalogRepository (Flat v2 Courses & Curricula)', () {
    late CatalogRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = CatalogRepository();
      await repo.loadCatalog();
    });

    test('loads verified flat courses, schools, and curricula without symlinks', () {
      expect(repo.visibleCourses.length, greaterThanOrEqualTo(140));
      expect(repo.schools, isNotEmpty);
      expect(repo.curricula, isNotEmpty);

      final cse306 = repo.getCourse('cse306');
      expect(cse306, isNotNull);
      expect(cse306!.title, contains('Computer Networks'));

      // Mislabeled upstream INT432 PDF (header=INT423) excluded from seed
      expect(repo.getCourse('INT432'), isNull);
    });

    test('saves and persists My Courses locally across calls', () async {
      expect(repo.savedCourses, isEmpty);

      final added = await repo.toggleSavedCourse('cse306');
      expect(added, isTrue);
      expect(repo.isCourseSaved('CSE306'), isTrue);
      expect(repo.savedCourses.map((c) => c.code), contains('CSE306'));

      await repo.addSavedCourses(['INT108', 'MTH174']);
      expect(repo.savedCourseCodes, containsAll(['CSE306', 'INT108', 'MTH174']));

      final removed = await repo.toggleSavedCourse('CSE306');
      expect(removed, isFalse);
      expect(repo.isCourseSaved('CSE306'), isFalse);
    });

    test('searches by code, title, and subject category', () {
      final exact = repo.searchCourses('CSE306');
      expect(exact, isNotEmpty);
      expect(exact.first.code, equals('CSE306'));

      final byTitle = repo.searchCourses('Python');
      expect(byTitle.any((c) => c.code == 'INT108'), isTrue);

      final filtered = repo.searchCourses(
        '',
        categoryFilter: 'Mathematics (MTH)',
      );
      expect(filtered, isNotEmpty);
      expect(filtered.every((c) => c.subjectCategory == 'Mathematics (MTH)'), isTrue);
    });

    test('merges remote savedCourseCodes without losing guest pins or duplicating', () async {
      await repo.addSavedCourses(['cse306', 'INT108', 'CSE306']);
      await repo.mergeRemoteSavedCourses(['INT108', 'mth174', 'CSE202']);
      expect(
        repo.savedCourseCodes,
        equals(['CSE306', 'INT108', 'MTH174', 'CSE202']),
      );
    });

    test('filters curricula by school and builds starter highlights', () {
      final cseCurricula = repo.curriculaForSchool('school_cse');
      expect(cseCurricula, isNotEmpty);
      expect(cseCurricula.every((c) => c.schoolId == 'school_cse'), isTrue);

      final starters = repo.starterHighlights(limit: 4);
      expect(starters, hasLength(4));
      expect(starters.first.code, equals('CSE306'));
    });
  });
}
