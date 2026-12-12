import 'package:flutter/material.dart';

/// Card wrapper with hover and keyboard focus indicators.
class InteractiveCard extends StatefulWidget {
  const InteractiveCard({
    super.key,
    required this.child,
    required this.onTap,
    this.borderRadius = 16,
    this.accentColor,
  });

  final Widget child;
  final VoidCallback onTap;
  final double borderRadius;
  final Color? accentColor;

  @override
  State<InteractiveCard> createState() => _InteractiveCardState();
}

class _InteractiveCardState extends State<InteractiveCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final radius = BorderRadius.circular(widget.borderRadius);
    final active = _hovered || _focused;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLowest,
          borderRadius: radius,
          border: Border.all(
            width: _focused ? 2 : 1,
            color: active
                ? accent.withValues(alpha: _focused ? 0.9 : 0.55)
                : theme.colorScheme.outlineVariant,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onFocusChange: (focused) => setState(() => _focused = focused),
            onTap: widget.onTap,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
