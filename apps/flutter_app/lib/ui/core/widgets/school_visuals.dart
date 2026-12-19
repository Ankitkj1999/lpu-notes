import 'package:flutter/material.dart';

import 'package:lpu_notes/domain/models/course_models.dart';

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
  'school_design': NodeVisualStyle(
    icon: Icons.design_services_outlined,
    accent: Color(0xFF9333EA),
  ),
  'school_hum': NodeVisualStyle(
    icon: Icons.record_voice_over_outlined,
    accent: Color(0xFF2563EB),
  ),
};

NodeVisualStyle visualStyleForSchoolId(
  String? schoolId, {
  required Color fallbackPrimary,
}) {
  if (schoolId != null && _schoolStyles.containsKey(schoolId)) {
    return _schoolStyles[schoolId]!;
  }
  return NodeVisualStyle(
    icon: Icons.menu_book_rounded,
    accent: fallbackPrimary,
  );
}

NodeVisualStyle visualStyleForCourse(
  CourseItem course, {
  required Color fallbackPrimary,
}) {
  return switch (course.prefix) {
    'CSE' || 'CSC' || 'CSD' || 'CSG' || 'CSR' => const NodeVisualStyle(
        icon: Icons.terminal_rounded,
        accent: Color(0xFFE86A2B),
      ),
    'INT' => const NodeVisualStyle(
        icon: Icons.hub_outlined,
        accent: Color(0xFF0284C7),
      ),
    'CAP' => const NodeVisualStyle(
        icon: Icons.code_rounded,
        accent: Color(0xFF4F46E5),
      ),
    'ECE' => const NodeVisualStyle(
        icon: Icons.memory_rounded,
        accent: Color(0xFF0891B2),
      ),
    'MEC' => const NodeVisualStyle(
        icon: Icons.precision_manufacturing_outlined,
        accent: Color(0xFFD97706),
      ),
    'MTH' => const NodeVisualStyle(
        icon: Icons.functions_rounded,
        accent: Color(0xFF7C3AED),
      ),
    'PHY' || 'CHE' => const NodeVisualStyle(
        icon: Icons.science_outlined,
        accent: Color(0xFF0D9488),
      ),
    'MGN' || 'MKT' => const NodeVisualStyle(
        icon: Icons.insights_rounded,
        accent: Color(0xFFE11D48),
      ),
    'PEA' || 'PEL' || 'PES' || 'PEV' => const NodeVisualStyle(
        icon: Icons.record_voice_over_outlined,
        accent: Color(0xFF2563EB),
      ),
    'FST' || 'IXD' => const NodeVisualStyle(
        icon: Icons.design_services_outlined,
        accent: Color(0xFF9333EA),
      ),
    'ENG' || 'FRN' || 'SPA' || 'PSY' => const NodeVisualStyle(
        icon: Icons.translate_rounded,
        accent: Color(0xFF059669),
      ),
    _ => visualStyleForSchoolId(course.schoolId, fallbackPrimary: fallbackPrimary),
  };
}
