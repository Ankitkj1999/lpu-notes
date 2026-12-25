import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'package:lpu_notes/domain/models/material_item.dart';

/// Backend sink for analytics calls so unit/widget tests can inspect events
/// without initializing Firebase.
abstract class AnalyticsSink {
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
    Map<String, Object>? parameters,
  });

  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  });
}

class FirebaseAnalyticsSink implements AnalyticsSink {
  FirebaseAnalyticsSink([FirebaseAnalytics? analytics])
      : _analytics = analytics;

  FirebaseAnalytics? _analytics;

  FirebaseAnalytics get _instance => _analytics ??= FirebaseAnalytics.instance;

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
    Map<String, Object>? parameters,
  }) {
    return _instance.logScreenView(
      screenName: screenName,
      screenClass: screenClass,
      parameters: parameters,
    );
  }

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) {
    return _instance.logEvent(name: name, parameters: parameters);
  }
}

class NoopAnalyticsSink implements AnalyticsSink {
  const NoopAnalyticsSink();

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
    Map<String, Object>? parameters,
  }) async {}

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {}
}

/// Lightweight, PII-free analytics wrapper over Firebase Analytics.
///
/// Automatically disables itself on unsupported desktop targets (Linux/Windows)
/// or when Firebase is not configured, and catches platform errors so telemetry
/// never interrupts study workflows.
class AnalyticsService {
  AnalyticsService({
    AnalyticsSink? sink,
    bool? enabled,
  })  : _enabled = enabled ?? _isPlatformSupportedAndConfigured(),
        _sink = sink ??
            ((enabled ?? _isPlatformSupportedAndConfigured())
                ? FirebaseAnalyticsSink()
                : const NoopAnalyticsSink());

  final bool _enabled;
  final AnalyticsSink _sink;
  String? _lastRouteKey;

  bool get isEnabled => _enabled;

  static bool _isPlatformSupportedAndConfigured() {
    if (!AppConfig.isFirebaseConfigured) return false;
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  static String _clamp(String value, [int maxLen = 100]) {
    final trimmed = value.trim();
    if (trimmed.length <= maxLen) return trimmed;
    return trimmed.substring(0, maxLen);
  }

  /// Maps a GoRouter URI to a clean, PII-free screen name + optional parameters.
  static ({String screenName, Map<String, Object>? parameters}) describeRoute(
    Uri uri,
  ) {
    final path = uri.path.isEmpty ? '/' : uri.path;
    final segments = uri.pathSegments;

    if (path == '/' || path == '/home') {
      return (screenName: 'home', parameters: null);
    }
    if (path == '/explore') {
      final view = uri.queryParameters['view'];
      return (
        screenName: view == 'curricula' ? 'explore_curricula' : 'explore',
        parameters: null,
      );
    }
    if (path == '/contribute' || path == '/upload') {
      final course = uri.queryParameters['course'];
      return (
        screenName: 'upload',
        parameters: course != null && course.isNotEmpty
            ? {'course_code': _clamp(course.toUpperCase(), 32)}
            : null,
      );
    }
    if (path == '/library') {
      return (screenName: 'offline_library', parameters: null);
    }
    if (path == '/moderation') {
      return (screenName: 'moderation', parameters: null);
    }
    if (path == '/admin') {
      return (screenName: 'admin', parameters: null);
    }
    if (path == '/profile') {
      return (screenName: 'profile', parameters: null);
    }
    if (path == '/about') {
      return (screenName: 'about', parameters: null);
    }
    if (path == '/privacy') {
      return (screenName: 'privacy', parameters: null);
    }
    if (path == '/terms') {
      return (screenName: 'terms', parameters: null);
    }
    if (path == '/delete-account') {
      return (screenName: 'delete_account', parameters: null);
    }
    if (segments.length >= 2 && segments[0] == 'course') {
      return (
        screenName: 'course_detail',
        parameters: {'course_code': _clamp(segments[1].toUpperCase(), 32)},
      );
    }
    if (segments.length >= 2 && segments[0] == 'reader') {
      return (
        screenName: 'pdf_reader',
        parameters: {'material_id': _clamp(segments[1], 100)},
      );
    }
    return (
      screenName: 'not_found',
      parameters: {'route_path': _clamp(path, 100)},
    );
  }

  /// Logs a GoRouter route transition once per distinct route URI.
  Future<void> logRoute(Uri uri) async {
    final key = uri.toString();
    if (_lastRouteKey == key) return;
    _lastRouteKey = key;

    final described = describeRoute(uri);
    await _safe(() {
      return _sink.logScreenView(
        screenName: described.screenName,
        screenClass: described.screenName,
        parameters: described.parameters,
      );
    });
  }

  Future<void> logCourseViewed({
    required String courseCode,
    required int materialCount,
  }) {
    return _safe(
      () => _sink.logEvent(
        name: 'course_view',
        parameters: {
          'course_code': _clamp(courseCode.toUpperCase(), 32),
          'material_count': materialCount,
        },
      ),
    );
  }

  Future<void> logCourseSaved({
    required String courseCode,
    required bool saved,
  }) {
    return _safe(
      () => _sink.logEvent(
        name: saved ? 'course_save' : 'course_unsave',
        parameters: {
          'course_code': _clamp(courseCode.toUpperCase(), 32),
        },
      ),
    );
  }

  Future<void> logCurriculumBatchSaved({
    required String label,
    required int courseCount,
  }) {
    return _safe(
      () => _sink.logEvent(
        name: 'curriculum_batch_save',
        parameters: {
          'curriculum_label': _clamp(label, 100),
          'course_count': courseCount,
        },
      ),
    );
  }

  Future<void> logSearch({
    required String query,
    required int resultCount,
    String? category,
  }) {
    final normalized = query.trim();
    if (normalized.length < 2) return Future.value();
    return _safe(
      () => _sink.logEvent(
        name: 'search',
        parameters: {
          'search_term': _clamp(normalized, 100),
          'result_count': resultCount,
          if (category != null && category.isNotEmpty)
            'category': _clamp(category, 64),
        },
      ),
    );
  }

  Future<void> logMaterialFilterChanged({
    required String courseCode,
    required String filterType,
  }) {
    return _safe(
      () => _sink.logEvent(
        name: 'material_filter',
        parameters: {
          'course_code': _clamp(courseCode.toUpperCase(), 32),
          'filter_type': _clamp(filterType, 32),
        },
      ),
    );
  }

  Future<void> logMaterialOpened(MaterialItem item) {
    return _safe(
      () => _sink.logEvent(
        name: 'material_open',
        parameters: {
          'material_id': _clamp(item.id, 100),
          'course_code': _clamp((item.courseCode ?? '').toUpperCase(), 32),
          'material_type': item.type.value,
          'file_format': item.format.value,
        },
      ),
    );
  }

  Future<void> logMaterialDownloaded(MaterialItem item) {
    return _safe(
      () => _sink.logEvent(
        name: 'material_download',
        parameters: {
          'material_id': _clamp(item.id, 100),
          'course_code': _clamp((item.courseCode ?? '').toUpperCase(), 32),
          'material_type': item.type.value,
          'file_format': item.format.value,
        },
      ),
    );
  }

  Future<void> logMaterialPinned(MaterialItem item, {required bool pinned}) {
    return _safe(
      () => _sink.logEvent(
        name: pinned ? 'material_pin_offline' : 'material_unpin_offline',
        parameters: {
          'material_id': _clamp(item.id, 100),
          'course_code': _clamp((item.courseCode ?? '').toUpperCase(), 32),
          'material_type': item.type.value,
        },
      ),
    );
  }

  Future<void> logMaterialUpvoted(MaterialItem item, {required bool upvoted}) {
    return _safe(
      () => _sink.logEvent(
        name: upvoted ? 'material_upvote' : 'material_unupvote',
        parameters: {
          'material_id': _clamp(item.id, 100),
          'course_code': _clamp((item.courseCode ?? '').toUpperCase(), 32),
          'material_type': item.type.value,
        },
      ),
    );
  }

  Future<void> logMaterialUploaded({
    required String courseCode,
    required StudyMaterialType type,
    required MaterialFormat format,
    required int sizeBytes,
  }) {
    return _safe(
      () => _sink.logEvent(
        name: 'material_upload',
        parameters: {
          'course_code': _clamp(courseCode.toUpperCase(), 32),
          'material_type': type.value,
          'file_format': format.value,
          'size_kb': (sizeBytes / 1024).round(),
        },
      ),
    );
  }

  Future<void> logSignIn({String method = 'google'}) {
    return _safe(
      () => _sink.logEvent(
        name: 'login',
        parameters: {'method': _clamp(method, 32)},
      ),
    );
  }

  Future<void> _safe(Future<void> Function() action) async {
    if (!_enabled) return;
    try {
      await action();
    } catch (_) {
      // Telemetry must never surface errors or block user flows.
    }
  }
}
