import 'package:flutter/material.dart';

/// MediGlow healthcare color palette:
/// White background with green, blue, and subtle cyan accents.
class AppColors {
  AppColors._();

  static const Color primaryTeal = Color(0xFF0E7C7B);
  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color accentCyan = Color(0xFF00ACC1);
  static const Color softCyanSurface = Color(0xFFE0F7FA);
  static const Color softGreenSurface = Color(0xFFE8F5E9);
  static const Color softBlueSurface = Color(0xFFE3F2FD);
  static const Color softAmberSurface = Color(0xFFFFF3E0);
  static const Color softRedSurface = Color(0xFFFFEBEE);

  static const Color background = Color(0xFFF7FAFC);
  static const Color cardBackground = Colors.white;
  static const Color textPrimary = Color(0xFF0F2942);
  static const Color textSecondary = Color(0xFF52657A);
  static const Color border = Color(0xFFE2E8F0);

  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFED6C02);
  static const Color error = Color(0xFFD32F2F);

  static Color compartmentColor(int compartment) {
    switch (compartment) {
      case 1:
        return primaryTeal;
      case 2:
        return primaryBlue;
      case 3:
        return accentCyan;
      case 4:
        return const Color(0xFF2E7D32);
      default:
        return primaryTeal;
    }
  }
}
