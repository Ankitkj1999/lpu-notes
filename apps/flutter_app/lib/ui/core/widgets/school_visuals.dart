import 'package:flutter/material.dart';

import 'package:lpu_notes/domain/models/academic_node.dart';

class NodeVisualStyle {
  const NodeVisualStyle({
    required this.icon,
    required this.accent,
  });

  final IconData icon;
  final Color accent;
}

const Map<String, NodeVisualStyle> _schoolStyles = {
  'school_cse': NodeVisualStyle(
    icon: Icons.terminal_rounded,
    accent: Color(0xFFE86A2B),
  ),
  'school_ece': NodeVisualStyle(
    icon: Icons.memory_rounded,
    accent: Color(0xFF0891B2),
  ),
  'school_me': NodeVisualStyle(
    icon: Icons.precision_manufacturing_outlined,
    accent: Color(0xFFD97706),
  ),
  'school_ce': NodeVisualStyle(
    icon: Icons.architecture_rounded,
    accent: Color(0xFF059669),
  ),
  'school_ca': NodeVisualStyle(
    icon: Icons.code_rounded,
    accent: Color(0xFF4F46E5),
  ),
  'school_biz': NodeVisualStyle(
    icon: Icons.insights_rounded,
    accent: Color(0xFFE11D48),
  ),
  'school_sci': NodeVisualStyle(
    icon: Icons.science_outlined,
    accent: Color(0xFF7C3AED),
  ),
  'school_bio': NodeVisualStyle(
    icon: Icons.biotech_outlined,
    accent: Color(0xFF0D9488),
  ),
  'school_agri': NodeVisualStyle(
    icon: Icons.eco_outlined,
    accent: Color(0xFF16A34A),
  ),
  'school_pharm': NodeVisualStyle(
    icon: Icons.medication_outlined,
    accent: Color(0xFFDB2777),
  ),
  'school_law': NodeVisualStyle(
    icon: Icons.gavel_rounded,
    accent: Color(0xFFB45309),
  ),
  'school_design': NodeVisualStyle(
    icon: Icons.design_services_outlined,
    accent: Color(0xFF9333EA),
  ),
  'school_hum': NodeVisualStyle(
    icon: Icons.psychology_outlined,
    accent: Color(0xFF2563EB),
  ),
  'school_hm': NodeVisualStyle(
    icon: Icons.restaurant_menu_rounded,
    accent: Color(0xFFEA580C),
  ),
  'school_edu': NodeVisualStyle(
    icon: Icons.cast_for_education_outlined,
    accent: Color(0xFF0284C7),
  ),
  'school_jfc': NodeVisualStyle(
    icon: Icons.movie_filter_outlined,
    accent: Color(0xFFC026D3),
  ),
};

NodeVisualStyle visualStyleForNode(
  AcademicNode node, {
  required Color fallbackPrimary,
}) {
  if (node.isSymlink) {
    return NodeVisualStyle(
      icon: Icons.link_rounded,
      accent: fallbackPrimary,
    );
  }
  final matched = _schoolStyles[node.id];
  if (matched != null) return matched;

  return switch (node.kind) {
    AcademicNodeKind.school => NodeVisualStyle(
        icon: Icons.account_balance_outlined,
        accent: fallbackPrimary,
      ),
    AcademicNodeKind.program => const NodeVisualStyle(
        icon: Icons.school_outlined,
        accent: Color(0xFF4F46E5),
      ),
    AcademicNodeKind.scheme => const NodeVisualStyle(
        icon: Icons.layers_outlined,
        accent: Color(0xFF0891B2),
      ),
    AcademicNodeKind.semester => const NodeVisualStyle(
        icon: Icons.calendar_view_week_outlined,
        accent: Color(0xFF059669),
      ),
    AcademicNodeKind.course => NodeVisualStyle(
        icon: Icons.menu_book_rounded,
        accent: fallbackPrimary,
      ),
    AcademicNodeKind.folder => const NodeVisualStyle(
        icon: Icons.folder_open_rounded,
        accent: Color(0xFFD97706),
      ),
  };
}
