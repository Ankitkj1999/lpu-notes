import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/domain/models/app_user.dart';
import 'package:lpu_notes/ui/core/theme/app_theme.dart';
import 'package:lpu_notes/ui/core/widgets/app_dependencies.dart';
import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:lpu_notes/ui/core/widgets/auth_gate_sheet.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _cachedCount = 0;
  int _cachedBytes = 0;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCacheSummary());
  }

  Future<void> _loadCacheSummary() async {
    final cache = AppScope.of(context).materialRepository.cacheService;
    final entries = await cache.listEntries();
    final total = await cache.totalCachedBytes();
    if (!mounted) return;
    setState(() {
      _cachedCount = entries.length;
      _cachedBytes = total;
    });
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _confirmAndDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete account & data?'),
        content: const Text(
          'This permanently deletes your LPU Notes sign-in profile, email and '
          'stream preferences, bookmarks, and encrypted offline PDFs stored on '
          'this device. You may be asked to re-verify your Google Sign-In '
          'before deletion completes.\n\n'
          'Previously published public study notes remain available to students '
          'unless you request removal at appatankit@gmail.com.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: AppTheme.destructiveConfirmButtonStyle(ctx),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    final deps = AppScope.of(context);
    try {
      try {
        await deps.materialRepository.cacheService.clearAll();
      } catch (_) {
        // Proceed with Firebase account removal even if local cache storage fails.
      }
      final deleted = await deps.authRepository.deleteAccount();
      if (!mounted) return;
      if (deleted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account and local study cache deleted.')),
        );
        context.go('/explore');
      } else {
        final msg =
            deps.authRepository.errorMessage ?? 'Could not delete account.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = AppScope.of(context);
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: deps.authRepository,
      builder: (context, _) {
        final user = deps.authRepository.user;

        return StickyFooterScrollView(
          maxWidth: 820,
          topPadding: 20,
          children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Student Profile',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/explore'),
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Back to Explore'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (user.isGuest) ...[
                  _GuestProfileCard(
                    onSignIn: () => ensureAuthenticated(
                      context,
                      actionLabel: 'view your profile & manage your account',
                    ),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: 14),
                    const _WebAppHintCard(),
                  ],
                ] else ...[
                  _IdentityCard(user: user),
                  const SizedBox(height: 14),
                  _MetricsPlaceholderCard(
                    cachedCount: _cachedCount,
                    cachedSizeLabel: _formatSize(_cachedBytes),
                    onOpenOffline: () => context.go('/library'),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: 14),
                    const _WebAppHintCard(),
                  ],
                  const SizedBox(height: 14),
                  _AccountManagementCard(
                    deleting: _deleting,
                    onOpenPrivacy: () => context.go('/privacy'),
                    onOpenDeleteInfo: () => context.go('/delete-account'),
                    onSignOut: _deleting
                        ? null
                        : () async {
                            await deps.authRepository.signOut();
                            if (context.mounted) {
                              context.go('/explore');
                            }
                          },
                    onDeleteAccount: _deleting ? null : _confirmAndDeleteAccount,
                  ),
                ],
              ],
        );
      },
    );
  }
}

class _GuestProfileCard extends StatelessWidget {
  const _GuestProfileCard({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Explore freely or sign in to sync your study profile',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'You are currently browsing as a guest. Sign in with Google to view '
              'your campus profile, pin PDFs offline, upload notes, or manage account deletion.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onSignIn,
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Continue with Google'),
            ),
          ],
        ),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()[0].toUpperCase()
        : 'L';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: theme.colorScheme.surfaceContainer,
              child: Text(
                initial,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.displayName,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (user.email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        avatar: const Icon(Icons.badge_outlined, size: 16),
                        label: Text('Role: ${user.role.value}'),
                      ),
                      Chip(
                        avatar: Icon(
                          user.isLpuVerified
                              ? Icons.verified_rounded
                              : Icons.school_outlined,
                          size: 16,
                          color: user.isLpuVerified
                              ? theme.colorScheme.primary
                              : null,
                        ),
                        label: Text(
                          user.isLpuVerified
                              ? 'LPU Verified Email'
                              : 'Standard Account',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricsPlaceholderCard extends StatelessWidget {
  const _MetricsPlaceholderCard({
    required this.cachedCount,
    required this.cachedSizeLabel,
    required this.onOpenOffline,
  });

  final int cachedCount;
  final String cachedSizeLabel;
  final VoidCallback onOpenOffline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Study Snapshot',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final cardA = Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$cachedCount cached PDFs',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$cachedSizeLabel stored encrypted on device',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          minimumSize: const Size(48, 36),
                        ),
                        onPressed: onOpenOffline,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                        iconAlignment: IconAlignment.end,
                        label: const Text('Open Offline Library'),
                      ),
                    ],
                  ),
                );
                final cardB = Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Subject Time & Insights',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Coming soon — track hours spent per course & exam prep.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                );

                if (constraints.maxWidth >= 520) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cardA),
                        const SizedBox(width: 12),
                        Expanded(child: cardB),
                      ],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cardA,
                    const SizedBox(height: 12),
                    cardB,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _WebAppHintCard extends StatelessWidget {
  const _WebAppHintCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 520;
          final info = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant,
                  ),
                ),
                child: Icon(
                  Icons.laptop_chromebook_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Study on your laptop too',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Open ${AppFooter.webAppHost} in any desktop browser — your pinned courses stay synced with Google Sign-In.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final copyButton = OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                const ClipboardData(text: AppFooter.webAppUrl),
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Copied ${AppFooter.webAppUrl} to clipboard',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy Link'),
          );

          return Padding(
            padding: const EdgeInsets.all(16),
            child: isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: info),
                      const SizedBox(width: 14),
                      copyButton,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      info,
                      const SizedBox(height: 12),
                      copyButton,
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _AccountManagementCard extends StatelessWidget {
  const _AccountManagementCard({
    required this.deleting,
    required this.onOpenPrivacy,
    required this.onOpenDeleteInfo,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  final bool deleting;
  final VoidCallback onOpenPrivacy;
  final VoidCallback onOpenDeleteInfo;
  final VoidCallback? onSignOut;
  final VoidCallback? onDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Account & Privacy Controls',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'You can sign out anytime or permanently delete your account '
              'and device study cache right here.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sign out'),
                ),
                TextButton(
                  onPressed: onOpenPrivacy,
                  child: const Text('Privacy Policy'),
                ),
                TextButton(
                  onPressed: onOpenDeleteInfo,
                  child: const Text('Data Deletion Details'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delete account',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Permanently removes your profile and local encrypted PDFs.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  style: AppTheme.subtleDestructiveButtonStyle(context),
                  onPressed: onDeleteAccount,
                  icon: deleting
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.error,
                          ),
                        )
                      : const Icon(Icons.delete_outline_rounded, size: 17),
                  label: Text(
                    deleting ? 'Deleting account…' : 'Delete account & data',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
