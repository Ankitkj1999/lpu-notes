import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/app_announcement.dart';

class AnnouncementRepository extends ChangeNotifier {
  AnnouncementRepository({
    List<AppAnnouncement>? initialAnnouncements,
  }) : _announcements = List<AppAnnouncement>.from(
          initialAnnouncements ?? const <AppAnnouncement>[],
        );

  static const _dismissedPrefsKey = 'dismissed_announcement_ids_v1';

  List<AppAnnouncement> _announcements;
  Set<String> _dismissedIds = <String>{};
  bool _loaded = false;
  bool _loading = false;

  bool get isLoaded => _loaded;
  bool get isLoading => _loading;

  List<AppAnnouncement> get activeAnnouncements => _announcements
      .where((a) => a.isActive && a.title.trim().isNotEmpty)
      .toList(growable: false);

  List<AppAnnouncement> get unreadAnnouncements => activeAnnouncements
      .where((a) => !_dismissedIds.contains(a.id))
      .toList(growable: false);

  AppAnnouncement? get latestUnread {
    final unread = unreadAnnouncements;
    return unread.isNotEmpty ? unread.first : null;
  }

  int get unreadCount => unreadAnnouncements.length;

  bool isDismissed(String id) => _dismissedIds.contains(id);

  Future<void> loadActive({bool force = false}) async {
    if (_loading || (_loaded && !force)) return;
    _loading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_dismissedPrefsKey) ?? const <String>[];
      _dismissedIds = saved.toSet();

      if (AppConfig.isFirebaseConfigured) {
        final snap = await FirebaseFirestore.instance
            .collection('announcements')
            .where('isActive', isEqualTo: true)
            .limit(20)
            .get();

        final items = snap.docs
            .map((d) => AppAnnouncement.fromMap(d.id, d.data()))
            .toList();
        items.sort((a, b) {
          final aTs = a.createdAt?.millisecondsSinceEpoch ?? 0;
          final bTs = b.createdAt?.millisecondsSinceEpoch ?? 0;
          return bTs.compareTo(aTs);
        });
        _announcements = items;
      }
      _loaded = true;
    } catch (_) {
      // Non-fatal: app remains fully usable if announcements fail to load.
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> dismiss(String id) async {
    if (!_dismissedIds.add(id)) return;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_dismissedPrefsKey, _dismissedIds.toList());
    } catch (_) {}
  }

  Future<void> dismissAll() async {
    final ids = activeAnnouncements.map((a) => a.id).toSet();
    if (ids.isEmpty) return;
    _dismissedIds.addAll(ids);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_dismissedPrefsKey, _dismissedIds.toList());
    } catch (_) {}
  }

  Future<void> publishAnnouncement({
    required String title,
    required String body,
    required AnnouncementKind kind,
    required String createdByUid,
    String? actionLabel,
    String? actionRoute,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.isEmpty || cleanBody.isEmpty) {
      throw ArgumentError('Title and message are required.');
    }

    final cleanLabel =
        (actionLabel?.trim().isNotEmpty ?? false) ? actionLabel!.trim() : null;
    final cleanRoute =
        (actionRoute?.trim().isNotEmpty ?? false) ? actionRoute!.trim() : null;

    if (!AppConfig.isFirebaseConfigured) {
      final id = 'local_${DateTime.now().millisecondsSinceEpoch}';
      _announcements = [
        AppAnnouncement(
          id: id,
          title: cleanTitle,
          body: cleanBody,
          kind: kind,
          actionLabel: cleanLabel,
          actionRoute: cleanRoute,
          isActive: true,
          createdBy: createdByUid,
          createdAt: DateTime.now(),
        ),
        ..._announcements,
      ];
      notifyListeners();
      return;
    }

    final docRef = FirebaseFirestore.instance.collection('announcements').doc();
    await docRef.set({
      'id': docRef.id,
      'title': cleanTitle,
      'body': cleanBody,
      'kind': kind.value,
      'actionLabel': cleanLabel,
      'actionRoute': cleanRoute,
      'isActive': true,
      'createdBy': createdByUid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await loadActive(force: true);
  }

  Future<void> deactivateAnnouncement(String id) async {
    _announcements =
        _announcements.where((a) => a.id != id).toList(growable: false);
    notifyListeners();

    if (!AppConfig.isFirebaseConfigured) return;

    await FirebaseFirestore.instance.collection('announcements').doc(id).update({
      'isActive': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
