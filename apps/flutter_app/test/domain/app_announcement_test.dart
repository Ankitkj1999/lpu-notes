import 'package:flutter_test/flutter_test.dart';
import 'package:lpu_notes/data/repositories/announcement_repository.dart';
import 'package:lpu_notes/domain/models/app_announcement.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('AppAnnouncement parses map and action availability', () {
    final item = AppAnnouncement.fromMap('ann_1', {
      'title': 'New CSE Notes',
      'body': 'CSE101 and CSE306 notes added.',
      'kind': 'materials',
      'actionLabel': 'Open CSE101',
      'actionRoute': '/course/CSE101',
      'isActive': true,
    });

    expect(item.id, 'ann_1');
    expect(item.kind, AnnouncementKind.materials);
    expect(item.hasAction, isTrue);
    expect(item.isActive, isTrue);
  });

  test('AnnouncementRepository tracks unread & dismissed state', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = AnnouncementRepository(
      initialAnnouncements: const [
        AppAnnouncement(
          id: 'a1',
          title: 'Update 1',
          body: 'First notice',
          kind: AnnouncementKind.update,
        ),
        AppAnnouncement(
          id: 'a2',
          title: 'Feedback',
          body: 'Tell us what subjects you need.',
          kind: AnnouncementKind.feedback,
        ),
      ],
    );

    await repo.loadActive();
    expect(repo.unreadCount, 2);
    expect(repo.latestUnread?.id, 'a1');

    await repo.dismiss('a1');
    expect(repo.unreadCount, 1);
    expect(repo.latestUnread?.id, 'a2');

    await repo.dismissAll();
    expect(repo.unreadCount, 0);
    expect(repo.latestUnread, isNull);
  });
}
