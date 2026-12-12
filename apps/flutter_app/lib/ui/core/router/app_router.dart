import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/material_item.dart';
import 'package:lpu_notes/ui/features/admin/views/admin_screen.dart';
import 'package:lpu_notes/ui/features/explorer/views/explorer_screen.dart';
import 'package:lpu_notes/ui/features/library/views/offline_library_screen.dart';
import 'package:lpu_notes/ui/features/moderation/views/moderation_screen.dart';
import 'package:lpu_notes/ui/features/reader/views/pdf_reader_screen.dart';
import 'package:lpu_notes/ui/features/upload/views/upload_screen.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';

GoRouter buildAppRouter(AppDependencies deps) {
  return GoRouter(
    initialLocation: '/explore',
    refreshListenable: deps.authRepository,
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => '/explore',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (context, state) => ExplorerScreen(
                  initialNodeId: state.uri.queryParameters['node'],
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
      GoRoute(
        path: '/upload',
        builder: (context, state) {
          final nodeId = state.uri.queryParameters['node'] ?? '';
          return UploadScreen(targetNodeId: nodeId);
        },
      ),
    ],
  );
}

class _AppShell extends StatelessWidget {
  const _AppShell({required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: deps.authRepository,
      builder: (context, _) {
        final user = deps.authRepository.user;
        final showStaffTabs = user.role.canModerate;

        final visibleBranchIndices = <int>[
          0,
          1,
          if (showStaffTabs) 2,
          if (showStaffTabs) 3,
        ];

        final selectedVisibleIdx =
            visibleBranchIndices.indexOf(navigationShell.currentIndex);
        final safeIndex = selectedVisibleIdx >= 0 ? selectedVisibleIdx : 0;

        void onSelect(int visibleIdx) {
          final branchIndex = visibleBranchIndices[visibleIdx];
          navigationShell.goBranch(
            branchIndex,
            initialLocation: branchIndex == navigationShell.currentIndex,
          );
        }

        final destinations = <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Explore',
          ),
          const NavigationDestination(
            icon: Icon(Icons.offline_pin_outlined),
            selectedIcon: Icon(Icons.offline_pin_rounded),
            label: 'Offline',
          ),
          if (showStaffTabs) ...[
            const NavigationDestination(
              icon: Icon(Icons.fact_check_outlined),
              selectedIcon: Icon(Icons.fact_check_rounded),
              label: 'Review',
            ),
            const NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'CMS',
            ),
          ],
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 760;

            return Scaffold(
              appBar: AppBar(
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'LN',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('LPU Notes'),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: 'Switch Light / Dark / System Theme',
                    onPressed: deps.themeController.cycleMode,
                    icon: const Icon(Icons.contrast_rounded),
                  ),
                  const SizedBox(width: 4),
                  if (user.isGuest)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: FilledButton.tonalIcon(
                        onPressed: () => ensureAuthenticated(
                          context,
                          actionLabel: 'sync & unlock full notes',
                        ),
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Google Sign-In'),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: PopupMenuButton<String>(
                        tooltip: user.email,
                        onSelected: (value) {
                          if (value == 'signout') {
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
                            value: 'signout',
                            child: Text('Sign out'),
                          ),
                        ],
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
                ],
              ),
              body: isWide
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
                        Expanded(child: navigationShell),
                      ],
                    )
                  : navigationShell,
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
