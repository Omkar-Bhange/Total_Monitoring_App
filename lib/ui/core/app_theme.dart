import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class AppColors {
  static const Color primary = Color(0xFF155EEF);
  static const Color primaryDark = Color(0xFF0E3F9E);
  static const Color navy = Color(0xFF0F1E3E);
  static const Color teal = Color(0xFF00A68A);
  static const Color background = Color(0xFFF4F7FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE3EBF6);
  static const Color textPrimary = Color(0xFF0F1E3E);
  static const Color textSecondary = Color(0xFF5B6B88);
  static const Color textMuted = Color(0xFF8A97B0);

  // Soft pastel KPI backgrounds
  static const Color blueTint = Color(0xFFEDF3FF);
  static const Color purpleTint = Color(0xFFF3EEFF);
  static const Color purple = Color(0xFF6D28D9);
  static const Color greenTint = Color(0xFFE9F8F0);
  static const Color green = Color(0xFF0F9D58);
  static const Color amberTint = Color(0xFFFFF4E5);
  static const Color amber = Color(0xFFD97706);
  static const Color cyanTint = Color(0xFFE7F7FA);
  static const Color cyan = Color(0xFF0284C7);
  static const Color redTint = Color(0xFFFEECEC);
  static const Color red = Color(0xFFDC2626);
}

class AppTheme {
  static ThemeData buildTheme({bool allowFontFetching = true}) {
    GoogleFonts.config.allowRuntimeFetching = allowFontFetching;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.teal,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.border,
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
    );

    final textTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );
    return base.copyWith(textTheme: textTheme);
  }
}

class Formatters {
  static final NumberFormat _inrNoDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );
  static final NumberFormat _inrWithDecimal = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  static final NumberFormat _indianInt = NumberFormat.decimalPattern('en_IN');

  static String currency(double amount, {bool decimals = false}) {
    return decimals
        ? _inrWithDecimal.format(amount)
        : _inrNoDecimal.format(amount);
  }

  static String compactInt(int value) => _indianInt.format(value);

  static String dateTime(DateTime? dt) {
    if (dt == null) return 'Never';
    final local = dt.toLocal();
    return DateFormat('dd MMM yyyy, hh:mm a').format(local);
  }

  static String shortTime(DateTime? dt) {
    if (dt == null) return '—';
    final local = dt.toLocal();
    return DateFormat('hh:mm a').format(local);
  }

  static String relative(DateTime? dt) {
    if (dt == null) return 'Never';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM').format(dt.toLocal());
  }
}
