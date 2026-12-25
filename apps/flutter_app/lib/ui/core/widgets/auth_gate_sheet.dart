import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import 'package:lpu_notes/config/app_config.dart';
import 'app_dependencies.dart';

Future<bool> ensureAuthenticated(
  BuildContext context, {
  required String actionLabel,
  @visibleForTesting bool forceGateForTest = false,
}) async {
  final authRepo = AppScope.of(context).authRepository;
  if (!authRepo.user.isGuest) return true;

  if (!AppConfig.isFirebaseConfigured && !forceGateForTest) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Preview mode active (Firebase env vars not set). Opening preview experience.',
        ),
      ),
    );
    return true;
  }

  final signedIn = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) => _AuthGateSheet(actionLabel: actionLabel),
  );

  return signedIn == true && !authRepo.user.isGuest;
}

class _AuthGateSheet extends StatelessWidget {
  const _AuthGateSheet({required this.actionLabel});
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final authRepo = AppScope.of(context).authRepository;
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: ListenableBuilder(
          listenable: authRepo,
          builder: (context, _) {
            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Sign in to $actionLabel',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Exploring programs and syllabi is open to everyone. '
                    'Sign in once with Google to read study materials in-app, '
                    'pin notes offline, upvote, or contribute.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (authRepo.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      authRepo.errorMessage!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: authRepo.isBusy
                          ? null
                          : () async {
                              final ok = await authRepo.signInWithGoogle();
                              if (ok && context.mounted) {
                                Navigator.of(context).pop(true);
                              }
                            },
                      icon: authRepo.isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.login_rounded),
                      label: const Text('Continue with Google'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      'Using @lpu.in / @lpu.co.in adds a Verified Campus badge',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
