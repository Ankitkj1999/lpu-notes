import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/domain/models/suggestion_item.dart';

void main() {
  group('MaterialItem & MaterialFormat (v2 multi-format)', () {
    test('maps extensions to MaterialFormat and MIME types accurately', () {
      expect(MaterialFormat.fromFileExt('pdf'), MaterialFormat.pdf);
      expect(MaterialFormat.fromFileExt('.PPTX'), MaterialFormat.office);
      expect(MaterialFormat.fromFileExt('doc'), MaterialFormat.office);
      expect(MaterialFormat.fromFileExt('jpeg'), MaterialFormat.image);
      expect(MaterialFormat.fromFileExt('png'), MaterialFormat.image);
      expect(MaterialFormat.fromFileExt('webp'), MaterialFormat.image);
      expect(MaterialFormat.fromFileExt('md'), MaterialFormat.text);
      expect(MaterialFormat.fromFileExt('txt'), MaterialFormat.text);

      expect(
        MaterialFormat.mimeTypeForExt('pptx'),
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      );
      expect(MaterialFormat.mimeTypeForExt('jpg'), 'image/jpeg');
      expect(MaterialFormat.mimeTypeForExt('pdf'), 'application/pdf');
    });

    test('parses multi-format fields and infers extension from r2Key when missing', () {
      final ppt = MaterialItem.fromMap('m_ppt', {
        'courseCode': 'cse306',
        'title': 'OSI Layer: Deck / Part 1?',
        'type': 'ppt',
        'r2Key': 'published/CSE306/m_ppt.pptx',
        'sha256': 'a' * 64,
        'sizeBytes': 2048,
        'pageCount': 0,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Student',
      });

      expect(ppt.courseCode, 'CSE306');
      expect(ppt.format, MaterialFormat.office);
      expect(ppt.fileExt, 'pptx');
      expect(ppt.formatBadgeLabel, 'PPTX');
      expect(ppt.isInlineViewable, isFalse);
      expect(ppt.downloadFileName, 'OSI_Layer_Deck_Part_1.pptx');
      expect(ppt.formattedSize, '2 KB');
    });

    test('falls back to legacy nodeId when courseCode is absent', () {
      final legacy = MaterialItem.fromMap('m_old', {
        'nodeId': 'int108',
        'title': 'Old Notes',
        'type': 'pyq',
        'r2Key': 'published/int108/m_old.pdf',
        'sha256': 'b' * 64,
        'sizeBytes': 1572864,
        'pageCount': 10,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Student',
      });

      expect(legacy.courseCode, 'INT108');
      expect(legacy.type, StudyMaterialType.pyq);
      expect(legacy.type.label, 'Tests & PYQs');
      expect(legacy.isInlineViewable, isTrue);
      expect(legacy.formattedSize, '1.5 MB');
    });

    test('maps legacy SuggestionType values gracefully', () {
      expect(
        SuggestionType.fromValue('new_folder'),
        SuggestionType.curriculumUpdate,
      );
      expect(
        SuggestionType.fromValue('syllabus_update'),
        SuggestionType.correction,
      );
      expect(SuggestionType.fromValue('new_course'), SuggestionType.newCourse);
    });

    test('parses folder/unit fields and resolves flexible folder grouping', () {
      final u2 = MaterialItem.fromMap('m_u2', {
        'courseCode': 'CSE101',
        'title': 'Loops Notes',
        'type': 'notes',
        'unit': 2,
        'unitTitle': 'Control Structures',
        'r2Key': 'published/CSE101/m_u2.pdf',
        'sha256': 'c' * 64,
        'sizeBytes': 1024,
        'pageCount': 3,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Student',
      });
      final u1 = MaterialItem.fromMap('m_u1', {
        'courseCode': 'CSE101',
        'title': 'Basics Notes',
        'type': 'notes',
        'unit': 1,
        'unitTitle': 'Intro to C',
        'r2Key': 'published/CSE101/m_u1.pdf',
        'sha256': 'd' * 64,
        'sizeBytes': 1024,
        'pageCount': 3,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Student',
      });
      final custom = MaterialItem.fromMap('m_fac', {
        'courseCode': 'CSE101',
        'title': 'Faculty Extra Slides',
        'type': 'notes',
        'unit': 1,
        'folder': 'Faculty Extra Slides',
        'r2Key': 'published/CSE101/m_fac.pdf',
        'sha256': 'e' * 64,
        'sizeBytes': 1024,
        'pageCount': 3,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Faculty',
      });
      final general = MaterialItem.fromMap('m_gen', {
        'courseCode': 'CSE101',
        'title': 'Overview',
        'type': 'notes',
        'r2Key': 'published/CSE101/m_gen.pdf',
        'sha256': 'f' * 64,
        'sizeBytes': 1024,
        'pageCount': 1,
        'status': 'published',
        'uploaderUid': 'u1',
        'uploaderName': 'Student',
      });

      expect(u2.folderLabel, 'Unit 2 · Control Structures');
      expect(custom.folderLabel, 'Faculty Extra Slides');
      expect(general.folderLabel, isNull);

      // Uncategorized-only lists do not produce folder groups (stay flat)
      expect(MaterialItem.groupByFolder([general]), isEmpty);

      // Mixed lists sort: numbered units -> custom folders -> General
      final groups = MaterialItem.groupByFolder([general, custom, u2, u1]);
      expect(groups.map((g) => g.label).toList(), [
        'Unit 1 · Intro to C',
        'Unit 2 · Control Structures',
        'Faculty Extra Slides',
        'General',
      ]);
      expect(groups[0].unitNumber, 1);
      expect(groups[2].unitNumber, isNull);

      final parsedUnit = MaterialItem.parseFolderInput('Unit 4 · Arrays in C');
      expect(parsedUnit.unit, 4);
      expect(parsedUnit.unitTitle, 'Arrays in C');
      expect(parsedUnit.folder, isNull);

      final parsedCustom = MaterialItem.parseFolderInput('Mid-Term Solutions');
      expect(parsedCustom.folder, 'Mid-Term Solutions');
      expect(parsedCustom.unit, isNull);
    });
  });
}
