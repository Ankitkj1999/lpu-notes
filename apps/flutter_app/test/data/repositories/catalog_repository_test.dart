import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/catalog_repository.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CatalogRepository (Flexible Folder Tree & Symlinks)', () {
    late CatalogRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = CatalogRepository();
      await repo.loadCatalog();
    });

    test('loads starter catalog schools and supports schemes with semesters', () {
      final schools = repo.childrenOf(null);
      expect(schools, isNotEmpty);
      expect(
        schools.any((n) => n.id == 'school_cse'),
        isTrue,
      );

      // Program -> Scheme -> Semester -> Course
      final cseChildren = repo.childrenOf('prog_btech_cse');
      expect(
        cseChildren.any((n) => n.kind == AcademicNodeKind.scheme),
        isTrue,
      );

      final schemeSemesters = repo.childrenOf('scheme_cse_2025');
      expect(
        schemeSemesters.every((n) => n.kind == AcademicNodeKind.semester),
        isTrue,
      );

      // Program -> Semester directly (without Scheme)
      final bbaSemesters = repo.childrenOf('prog_bba');
      expect(
        bbaSemesters.any((n) => n.kind == AcademicNodeKind.semester),
        isTrue,
      );
    });

    test('resolves shared course symlinks without duplicating notes', () {
      final linked = repo.getNode('link_aiml_cse306');
      expect(linked, isNotNull);
      expect(linked!.isSymlink, isTrue);

      final resolved = repo.resolveEffectiveNode(linked);
      expect(resolved?.id, equals('course_cse306'));
      expect(resolved?.blocks.syllabus?.hasContent, isTrue);

      // Children of symlink folder resolve to canonical course subfolders
      final subfolders = repo.childrenOf('link_aiml_cse306');
      expect(subfolders.any((n) => n.id == 'folder_cse306_pyq'), isTrue);
    });

    test('searches across programs and course codes', () {
      final hits = repo.search('CSE306');
      expect(hits, isNotEmpty);
      expect(hits.any((n) => n.code == 'CSE306'), isTrue);
    });
  });
}
