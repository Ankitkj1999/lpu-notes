import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Returns true when [event] is a bare Cmd+K (macOS) or Ctrl+K shortcut press.
bool isSearchFocusShortcut(KeyEvent event) {
  if (event is! KeyDownEvent) return false;
  if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
  final kb = HardwareKeyboard.instance;
  return (kb.isControlPressed || kb.isMetaPressed) &&
      !kb.isAltPressed &&
      !kb.isShiftPressed;
}

/// Subtle keycap badge shown inside desktop search inputs (`⌘K` or `Ctrl K`).
class SearchShortcutHint extends StatelessWidget {
  const SearchShortcutHint({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isApple = defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;

    return ExcludeSemantics(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                isApple ? '⌘K' : 'Ctrl K',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
