import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/domain/models/academic_node.dart';
import 'package:lpu_notes/ui/features/explorer/views/widgets/optional_blocks_section.dart';

void main() {
  testWidgets(
    'shows syllabus block when present and hides syllabus block when absent',
    (WidgetTester tester) async {
      const courseWithSyllabus = AcademicNode(
        id: 'course_cse306',
        parentId: 'sem_3',
        kind: AcademicNodeKind.course,
        title: 'Computer Networks',
        code: 'CSE306',
        slug: 'cse306',
        order: 1,
        blocks: NodeBlocks(
          syllabus: SyllabusBlock(
            version: '2025-v1',
            units: [
              SyllabusUnit(unit: 1, title: 'OSI Model', topics: ['TCP/IP']),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OptionalBlocksSection(node: courseWithSyllabus),
          ),
        ),
      );

      expect(find.text('Course Syllabus'), findsOneWidget);
      expect(find.textContaining('Contribute Syllabus'), findsNothing);

      const courseWithoutSyllabus = AcademicNode(
        id: 'course_cse202',
        parentId: 'sem_3',
        kind: AcademicNodeKind.course,
        title: 'OOP',
        code: 'CSE202',
        slug: 'cse202',
        order: 2,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionalBlocksSection(
              node: courseWithoutSyllabus,
              onContributeSyllabus: () {},
            ),
          ),
        ),
      );

      expect(find.text('Course Syllabus'), findsNothing);
      expect(find.textContaining('Contribute Syllabus'), findsOneWidget);
    },
  );
}
