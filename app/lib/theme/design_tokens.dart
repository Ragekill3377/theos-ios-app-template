import 'package:material_ui/material_ui.dart';

/// Centralized spacing scale used across the template.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Centralized corner radius scale.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 20;
}

/// Centralized color seed and semantic palette helpers.
abstract final class AppColors {
  static const Color seed = Color(0xFF3D5AFE);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFEF6C00);
  static const Color danger = Color(0xFFC62828);
}
