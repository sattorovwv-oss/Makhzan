import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Palette tokens ported 1:1 from the HTML prototype.
class Pal {
  final Color bg, surface, surface2, surface3, line, line2, text, muted, faint;
  final Color accent, accent2, onAccent, accentSoft, danger;
  final bool dark;
  const Pal({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.line,
    required this.line2,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.accent2,
    required this.onAccent,
    required this.accentSoft,
    required this.danger,
    required this.dark,
  });

  static const darkPal = Pal(
    bg: Color(0xFF0B0D12),
    surface: Color(0xFF13161D),
    surface2: Color(0xFF1A1E27),
    surface3: Color(0xFF252A35),
    line: Color(0x12FFFFFF),
    line2: Color(0x21FFFFFF),
    text: Color(0xFFF2EDE3),
    muted: Color(0xFFA0A5AF),
    faint: Color(0xFF81878F),
    accent: Color(0xFFD4AF37),
    accent2: Color(0xFFE9CC6E),
    onAccent: Color(0xFF17130A),
    accentSoft: Color(0x21D4AF37),
    danger: Color(0xFFFF7A6B),
    dark: true,
  );

  static const lightPal = Pal(
    bg: Color(0xFFF5F1E8),
    surface: Color(0xFFFFFDF8),
    surface2: Color(0xFFEFE9DC),
    surface3: Color(0xFFE3DBCA),
    line: Color(0x17322310),
    line2: Color(0x2B322310),
    text: Color(0xFF1E1A13),
    muted: Color(0xFF5F584B),
    faint: Color(0xFF776F62),
    accent: Color(0xFF9C7A1E),
    accent2: Color(0xFFC29A2E),
    onAccent: Color(0xFFFFFAF0),
    accentSoft: Color(0x1F9C7A1E),
    danger: Color(0xFFC0392B),
    dark: false,
  );

  static Pal of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkPal : lightPal;
}

/// Reader colour themes (OLED / Night / Sepia / Paper).
class ReaderPal {
  final Color bg, text, muted, line, surface;
  final bool light;
  const ReaderPal(this.bg, this.text, this.muted, this.line, this.surface, this.light);

  static const Map<String, ReaderPal> all = {
    'oled': ReaderPal(Color(0xFF0B0D12), Color(0xFFE9E3D6), Color(0xFF8D887B),
        Color(0x17FFFFFF), Color(0xFF151821), false),
    'sepia': ReaderPal(Color(0xFFF2E6CD), Color(0xFF3A2E1D), Color(0xFF75644A),
        Color(0x26503714), Color(0xFFE7D7B8), true),
    'paper': ReaderPal(Color(0xFFFBFAF6), Color(0xFF1F1D19), Color(0xFF67625A),
        Color(0x17000000), Color(0xFFEEECE5), true),
  };
}

const kAmber = Color(0xFFD4AF37); // gold accent

const Map<String, Color> kHighlight = {
  'amber': Color(0xFFD4AF37),
  'rose': Color(0xFFFF6F91),
  'teal': Color(0xFF3CC8B4),
};

TextStyle serif({double size = 15, FontWeight w = FontWeight.w600, Color? color, double? height, FontStyle? style}) =>
    GoogleFonts.lora(fontSize: size, fontWeight: w, color: color, height: height, fontStyle: style);

TextStyle sans({double size = 14, FontWeight w = FontWeight.w400, Color? color, double? height, double? spacing}) =>
    GoogleFonts.inter(fontSize: size, fontWeight: w, color: color, height: height, letterSpacing: spacing);

ThemeData buildTheme(bool dark) {
  final p = dark ? Pal.darkPal : Pal.lightPal;
  final base = ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: p.accent,
      onPrimary: p.onAccent,
      surface: p.surface,
      onSurface: p.text,
      error: p.danger,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: p.text, displayColor: p.text),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.35),
      selectionHandleColor: p.accent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: p.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
