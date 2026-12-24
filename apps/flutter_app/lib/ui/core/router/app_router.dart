import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/data/services/pwa_install_service.dart';
import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/core/widgets/announcement_widgets.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/empty_state.dart';
import 'package:lpu_notes/ui/core/widgets/get_app_button.dart';
import 'package:lpu_notes/ui/features/admin/views/admin_screen.dart';
import 'package:lpu_notes/ui/features/course/views/course_detail_screen.dart';
import 'package:lpu_notes/ui/features/explorer/views/explorer_screen.dart';
import 'package:lpu_notes/ui/features/home/views/my_courses_screen.dart';
import 'package:lpu_notes/ui/features/info/views/info_pages.dart';
import 'package:lpu_notes/ui/features/library/views/offline_library_screen.dart';
import 'package:lpu_notes/ui/features/moderation/views/moderation_screen.dart';
import 'package:lpu_notes/ui/features/profile/views/profile_screen.dart';
import 'package:lpu_notes/ui/features/reader/views/pdf_reader_screen.dart';
import 'package:lpu_notes/ui/features/upload/views/upload_screen.dart';

GoRouter buildAppRouter(AppDependencies deps) {
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return GoRouter(
    initialLocation: '/home',
    errorBuilder: (context, state) => _LpuShellFrame(
      currentPath: state.uri.path,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyStateCard(
            icon: Icons.link_off_rounded,
            title: 'Page not found',
            message:
                'We could not find "${state.uri.path}". Return to your courses or explore the catalog.',
            actionLabel: 'Back to My Courses',
            onAction: () => context.go('/home'),
          ),
        ),
      ),
    ),
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => '/home',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _LpuShellFrame(
            currentPath: state.uri.path,
            navigationShell: navigationShell,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const MyCoursesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => ExplorerScreen(
                  initialView: state.uri.queryParameters['view'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/contribute',
                builder: (context, state) => UploadScreen(
                  initialCourseCode: state.uri.queryParameters['course'],
                  initialType: state.uri.queryParameters['type'],
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const OfflineLibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/moderation',
                builder: (context, state) => const ModerationScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin',
                builder: (context, state) => const AdminScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/course/:code',
        builder: (context, state) => _LpuShellFrame(
          currentPath: state.uri.path,
          body: CourseDetailScreen(
            courseCode: state.pathParameters['code'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/upload',
        builder: (context, state) => _LpuShellFrame(
          currentPath: '/upload',
          body: UploadScreen(
            initialCourseCode: state.uri.queryParameters['course'] ??
                state.uri.queryParameters['node'],
            initialType: state.uri.queryParameters['type'],
          ),
        ),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => const _LpuShellFrame(
          currentPath: '/about',
          body: AboutScreen(),
        ),
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const _LpuShellFrame(
          currentPath: '/privacy',
          body: PrivacyPolicyScreen(),
        ),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const _LpuShellFrame(
          currentPath: '/terms',
          body: TermsOfUseScreen(),
        ),
      ),
      GoRoute(
        path: '/delete-account',
        builder: (context, state) => const _LpuShellFrame(
          currentPath: '/delete-account',
          body: DeleteAccountInfoScreen(),
        ),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const _LpuShellFrame(
          currentPath: '/profile',
          body: ProfileScreen(),
        ),
      ),
      GoRoute(
        path: '/reader/:materialId',
        builder: (context, state) {
          final materialId = state.pathParameters['materialId']!;
          final extra = state.extra is MaterialItem
              ? state.extra as MaterialItem
              : null;
          return PdfReaderScreen(
            materialId: materialId,
            initialItem: extra,
          );
        },
      ),
    ],
  );
}

class _LpuShellFrame extends StatelessWidget {
  const _LpuShellFrame({
    required this.currentPath,
    this.navigationShell,
    this.body,
  });

  final String currentPath;
  final StatefulNavigationShell? navigationShell;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([deps.authRepository, deps.themeController]),
      builder: (context, _) {
        final user = deps.authRepository.user;
        final showStaffTabs = user.role.canModerate;

        final visibleBranchIndices = <int>[
          0, // My Courses
          1, // Explore
          2, // Contribute
          3, // Offline
          if (showStaffTabs) 4, // Review
          if (showStaffTabs) 5, // CMS
        ];

        final shellIdx = navigationShell?.currentIndex ??
            (currentPath.startsWith('/explore')
                ? 1
                : (currentPath.startsWith('/contribute') ||
                        currentPath.startsWith('/upload'))
                    ? 2
                    : currentPath.startsWith('/library')
                        ? 3
                        : 0);
        final selectedVisibleIdx = visibleBranchIndices.indexOf(shellIdx);
        final safeIndex = selectedVisibleIdx >= 0 ? selectedVisibleIdx : 0;

        void onSelect(int visibleIdx) {
          final branchIndex = visibleBranchIndices[visibleIdx];
          if (navigationShell != null) {
            navigationShell!.goBranch(
              branchIndex,
              initialLocation: branchIndex == navigationShell!.currentIndex,
            );
            return;
          }
          const routes = [
            '/home',
            '/explore',
            '/contribute',
            '/library',
            '/moderation',
            '/admin',
          ];
          context.go(routes[branchIndex]);
        }

        final destinations = <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.bookmarks_outlined),
            selectedIcon: Icon(Icons.bookmarks_rounded),
            label: 'Courses',
          ),
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Explore',
          ),
          const NavigationDestination(
            icon: Icon(Icons.upload_file_outlined),
            selectedIcon: Icon(Icons.upload_file_rounded),
            label: 'Upload',
          ),
          const NavigationDestination(
            icon: Icon(Icons.offline_pin_outlined),
            selectedIcon: Icon(Icons.offline_pin_rounded),
            label: 'Offline',
          ),
          if (showStaffTabs) ...[
            const NavigationDestination(
              icon: _ReviewBadgeIcon(selected: false),
              selectedIcon: _ReviewBadgeIcon(selected: true),
              label: 'Review',
            ),
            const NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'CMS',
            ),
          ],
        ];

        final themeIcon = switch (deps.themeController.mode) {
          ThemeMode.light => Icons.light_mode_outlined,
          ThemeMode.dark => Icons.dark_mode_outlined,
          ThemeMode.system => Icons.contrast_rounded,
        };

        final content = navigationShell ?? body!;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 760;
            final showHeaderLinks = constraints.maxWidth >= 880;

            return Scaffold(
              appBar: AppBar(
                bottom: PreferredSize(
                  preferredSize: const Size.fromHeight(1),
                  child: Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
                title: Semantics(
                  button: true,
                  label: 'LPU Notes, go to My Courses home',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => context.go('/home'),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ExcludeSemantics(
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFF97316),
                                      Color(0xFFC2410C),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  boxShadow: [
                                    BoxShadow(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.25),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'LN',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Flexible(
                              child: Text(
                                'LPU Notes',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (constraints.maxWidth >= 980) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'BETA',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                actions: [
                  if (showHeaderLinks) ...[
                    _HeaderNavLink(
                      label: 'About',
                      active: currentPath == '/about',
                      onTap: () => context.go('/about'),
                    ),
                    _HeaderNavLink(
                      label: 'Privacy',
                      active: currentPath == '/privacy',
                      onTap: () => context.go('/privacy'),
                    ),
                    _HeaderNavLink(
                      label: 'Terms',
                      active: currentPath == '/terms',
                      onTap: () => context.go('/terms'),
                    ),
                    const SizedBox(width: 4),
                    const AppInstallActionButton(),
                    const SizedBox(width: 4),
                  ] else
                    PopupMenuButton<String>(
                      tooltip: 'About, Privacy & Terms',
                      icon: const Icon(Icons.info_outline_rounded),
                      onSelected: (route) {
                        if (route == '_install_app') {
                          const client = PlatformPwaInstallClient();
                          final kind = resolveInstallAction(
                            isWeb: client.isWeb,
                            isStandalone: client.isStandalone,
                            platform: client.platform,
                            canPromptInstall: client.canInstall,
                          );
                          performInstallAction(context, kind, client: client);
                          return;
                        }
                        context.go(route);
                      },
                      itemBuilder: (_) {
                        const client = PlatformPwaInstallClient();
                        final installKind = resolveInstallAction(
                          isWeb: client.isWeb,
                          isStandalone: client.isStandalone,
                          platform: client.platform,
                          canPromptInstall: client.canInstall,
                        );
                        final meta = installActionMeta(installKind);
                        return [
                          if (installKind != AppInstallActionKind.none)
                            PopupMenuItem(
                              value: '_install_app',
                              child: Text(meta.label),
                            ),
                          const PopupMenuItem(
                            value: '/about',
                            child: Text('About & Contact'),
                          ),
                          const PopupMenuItem(
                            value: '/privacy',
                            child: Text('Privacy Policy'),
                          ),
                          const PopupMenuItem(
                            value: '/terms',
                            child: Text('Terms of Use'),
                          ),
                        ];
                      },
                    ),
                  const NotificationsBellButton(),
                  IconButton(
                    tooltip: 'Switch Light / Dark / System Theme',
                    onPressed: deps.themeController.cycleMode,
                    icon: Icon(themeIcon),
                  ),
                  const SizedBox(width: 4),
                  if (user.isGuest)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: FilledButton.tonalIcon(
                        onPressed: () => ensureAuthenticated(
                          context,
                          actionLabel: 'sync & unlock full notes',
                        ),
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: Text(
                          constraints.maxWidth < 460
                              ? 'Sign In'
                              : 'Google Sign-In',
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Semantics(
                        button: true,
                        label: 'Account menu for ${user.displayName}',
                        child: PopupMenuButton<String>(
                          tooltip: 'Account menu (${user.email})',
                          onSelected: (value) {
                            if (value == 'profile') {
                              context.go('/profile');
                            } else if (value == 'signout') {
                              deps.authRepository.signOut();
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              enabled: false,
                              child: Text(
                                '${user.displayName} (${user.role.value})',
                              ),
                            ),
                            const PopupMenuDivider(),
                            const PopupMenuItem(
                              value: 'profile',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.person_outline_rounded, size: 18),
                                title: Text('Profile & Account'),
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'signout',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.logout_rounded, size: 18),
                                title: Text('Sign out'),
                              ),
                            ),
                          ],
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            child: Center(
                              child: Chip(
                                avatar: Icon(
                                  user.isLpuVerified
                                      ? Icons.verified_rounded
                                      : Icons.person_outline,
                                  size: 16,
                                  color: theme.colorScheme.primary,
                                ),
                                label: Text(
                                  user.displayName.split(' ').first,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              body: Column(
                children: [
                  const AnnouncementBanner(),
                  Expanded(
                    child: isWide
                        ? Row(
                            children: [
                              NavigationRail(
                                selectedIndex: safeIndex,
                                onDestinationSelected: onSelect,
                                labelType: NavigationRailLabelType.all,
                                destinations: destinations
                                    .map(
                                      (d) => NavigationRailDestination(
                                        icon: d.icon,
                                        selectedIcon: d.selectedIcon,
                                        label: Text(d.label),
                                      ),
                                    )
                                    .toList(),
                              ),
                              VerticalDivider(
                                width: 1,
                                color: theme.colorScheme.outlineVariant,
                              ),
                              Expanded(child: content),
                            ],
                          )
                        : content,
                  ),
                ],
              ),
              bottomNavigationBar: isWide
                  ? null
                  : NavigationBar(
                      selectedIndex: safeIndex,
                      onDestinationSelected: onSelect,
                      destinations: destinations,
                    ),
            );
          },
        );
      },
    );
  }
}

class _HeaderNavLink extends StatelessWidget {
  const _HeaderNavLink({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: active,
      button: true,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: active
              ? theme.colorScheme.onPrimaryContainer
              : theme.colorScheme.onSurfaceVariant,
          backgroundColor: active
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.78)
              : Colors.transparent,
          textStyle: TextStyle(
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            fontSize: 13.5,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Live pending review count badge shown only to moderators and admins.
class _ReviewBadgeIcon extends StatefulWidget {
  const _ReviewBadgeIcon({required this.selected});
  final bool selected;

  @override
  State<_ReviewBadgeIcon> createState() => _ReviewBadgeIconState();
}

class _ReviewBadgeIconState extends State<_ReviewBadgeIcon> {
  StreamSubscription<int>? _materialsSub;
  StreamSubscription<int>? _suggestionsSub;
  int _materialsCount = 0;
  int _suggestionsCount = 0;
  bool _materialsLoaded = false;
  bool _suggestionsLoaded = false;
  bool _subscribed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subscribed) return;
    _subscribed = true;
    final deps = AppScope.of(context);
    _materialsSub = deps.materialRepository
        .watchPendingModerationCount()
        .listen(
          (count) {
            if (!mounted) return;
            final increased = _materialsLoaded && count > _materialsCount;
            setState(() {
              _materialsCount = count;
              _materialsLoaded = true;
            });
            if (increased) {
              _notifyNewItem('New upload waiting in Review queue');
            }
          },
          onError: (_) {},
        );
    _suggestionsSub = deps.catalogRepository
        .watchPendingSuggestionsCount()
        .listen(
          (count) {
            if (!mounted) return;
            final increased = _suggestionsLoaded && count > _suggestionsCount;
            setState(() {
              _suggestionsCount = count;
              _suggestionsLoaded = true;
            });
            if (increased) {
              _notifyNewItem('New course request waiting in Review queue');
            }
          },
          onError: (_) {},
        );
  }

  void _notifyNewItem(String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Review',
          onPressed: () {
            if (mounted) context.go('/moderation');
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _materialsSub?.cancel();
    _suggestionsSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _materialsCount + _suggestionsCount;
    final icon = Icon(
      widget.selected ? Icons.fact_check_rounded : Icons.fact_check_outlined,
    );
    if (total <= 0) return icon;
    return Badge(
      label: Text(total > 99 ? '99+' : '$total'),
      child: icon,
    );
  }
}
