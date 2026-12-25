import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/services/analytics_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';

class _RecordedEvent {
  _RecordedEvent({
    required this.kind,
    required this.name,
    this.screenClass,
    this.parameters,
  });

  final String kind; // 'screen' | 'event'
  final String name;
  final String? screenClass;
  final Map<String, Object>? parameters;
}

class _RecordingSink implements AnalyticsSink {
  final List<_RecordedEvent> events = [];
  bool shouldThrow = false;

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    if (shouldThrow) throw StateError('sink failure');
    events.add(
      _RecordedEvent(kind: 'event', name: name, parameters: parameters),
    );
  }

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
    Map<String, Object>? parameters,
  }) async {
    if (shouldThrow) throw StateError('sink failure');
    events.add(
      _RecordedEvent(
        kind: 'screen',
        name: screenName,
        screenClass: screenClass,
        parameters: parameters,
      ),
    );
  }
}

void main() {
  const sampleMaterial = MaterialItem(
    id: 'mat_cse306_pyq_1',
    courseCode: 'cse306',
    title: 'Mid-Term PYQ',
    type: StudyMaterialType.pyq,
    format: MaterialFormat.pdf,
    r2Key: 'published/CSE306/mat_cse306_pyq_1.pdf',
    sha256: 'abc123',
    sizeBytes: 2048,
    pageCount: 4,
    status: MaterialStatus.published,
    uploaderUid: 'u1',
    uploaderName: 'Student',
  );

  group('AnalyticsService.describeRoute', () {
    test('maps all primary, info, course, and reader routes cleanly', () {
      expect(AnalyticsService.describeRoute(Uri.parse('/')).screenName, 'home');
      expect(
        AnalyticsService.describeRoute(Uri.parse('/home')).screenName,
        'home',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/explore')).screenName,
        'explore',
      );
      expect(
        AnalyticsService.describeRoute(
          Uri.parse('/explore?view=curricula'),
        ).screenName,
        'explore_curricula',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/library')).screenName,
        'offline_library',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/privacy')).screenName,
        'privacy',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/about')).screenName,
        'about',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/terms')).screenName,
        'terms',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/delete-account')).screenName,
        'delete_account',
      );
      expect(
        AnalyticsService.describeRoute(Uri.parse('/profile')).screenName,
        'profile',
      );

      final course = AnalyticsService.describeRoute(Uri.parse('/course/cse306'));
      expect(course.screenName, 'course_detail');
      expect(course.parameters, {'course_code': 'CSE306'});

      final reader = AnalyticsService.describeRoute(
        Uri.parse('/reader/mat_123'),
      );
      expect(reader.screenName, 'pdf_reader');
      expect(reader.parameters, {'material_id': 'mat_123'});

      final upload = AnalyticsService.describeRoute(
        Uri.parse('/upload?course=int108'),
      );
      expect(upload.screenName, 'upload');
      expect(upload.parameters, {'course_code': 'INT108'});

      final unknown = AnalyticsService.describeRoute(Uri.parse('/missing'));
      expect(unknown.screenName, 'not_found');
      expect(unknown.parameters, {'route_path': '/missing'});
    });
  });

  group('AnalyticsService event logging', () {
    test('deduplicates consecutive identical route views', () async {
      final sink = _RecordingSink();
      final service = AnalyticsService(sink: sink, enabled: true);

      await service.logRoute(Uri.parse('/course/cse306'));
      await service.logRoute(Uri.parse('/course/cse306'));
      await service.logRoute(Uri.parse('/course/int108'));
      await service.logRoute(Uri.parse('/course/cse306'));

      expect(sink.events.length, 3);
      expect(sink.events.map((e) => e.parameters?['course_code']), [
        'CSE306',
        'INT108',
        'CSE306',
      ]);
    });

    test('ignores single-char search queries and clamps long terms', () async {
      final sink = _RecordingSink();
      final service = AnalyticsService(sink: sink, enabled: true);

      await service.logSearch(query: 'a', resultCount: 10);
      expect(sink.events, isEmpty);

      final longQuery = 'x' * 140;
      await service.logSearch(
        query: '  $longQuery  ',
        resultCount: 3,
        category: 'CSE',
      );
      expect(sink.events.length, 1);
      final e = sink.events.single;
      expect(e.name, 'search');
      expect((e.parameters?['search_term'] as String).length, 100);
      expect(e.parameters?['result_count'], 3);
      expect(e.parameters?['category'], 'CSE');
    });

    test('emits normalized course, material, upload, and login events', () async {
      final sink = _RecordingSink();
      final service = AnalyticsService(sink: sink, enabled: true);

      await service.logCourseViewed(courseCode: 'cse306', materialCount: 12);
      await service.logCourseSaved(courseCode: 'cse306', saved: true);
      await service.logMaterialOpened(sampleMaterial);
      await service.logMaterialDownloaded(sampleMaterial);
      await service.logMaterialPinned(sampleMaterial, pinned: true);
      await service.logMaterialUpvoted(sampleMaterial, upvoted: false);
      await service.logMaterialUploaded(
        courseCode: 'int108',
        type: StudyMaterialType.notes,
        format: MaterialFormat.pdf,
        sizeBytes: 102400,
      );
      await service.logSignIn();

      expect(sink.events.map((e) => e.name), [
        'course_view',
        'course_save',
        'material_open',
        'material_download',
        'material_pin_offline',
        'material_unupvote',
        'material_upload',
        'login',
      ]);
      expect(sink.events[0].parameters, {
        'course_code': 'CSE306',
        'material_count': 12,
      });
      expect(sink.events[2].parameters, {
        'material_id': 'mat_cse306_pyq_1',
        'course_code': 'CSE306',
        'material_type': 'pyq',
        'file_format': 'pdf',
      });
      expect(sink.events[6].parameters?['size_kb'], 100);
    });

    test('does nothing when disabled and swallows sink errors safely', () async {
      final sink = _RecordingSink();
      final disabled = AnalyticsService(sink: sink, enabled: false);
      await disabled.logRoute(Uri.parse('/home'));
      await disabled.logCourseViewed(courseCode: 'CSE101', materialCount: 1);
      expect(sink.events, isEmpty);

      sink.shouldThrow = true;
      final enabled = AnalyticsService(sink: sink, enabled: true);
      await expectLater(
        enabled.logCourseViewed(courseCode: 'CSE101', materialCount: 1),
        completes,
      );
    });
  });
}
