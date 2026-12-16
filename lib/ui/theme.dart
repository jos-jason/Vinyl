import 'package:flutter/material.dart';

/// The looks Vinyl can wear. Every color the UI uses comes from the
/// [VinylPalette] of the current style, never a literal, so a new style is a
/// new pair of palettes and nothing else.
enum VinylStyle {
  /// Black and white, like the iOS system colors (the original Vinyl and
  /// Cassette look). The default.
  blackWhite('Black & white'),

  /// Cream paper with teal, like the Browser and Timer apps.
  creamTeal('Cream & teal');

  const VinylStyle(this.label);
  final String label;
}

class VinylPalette extends ThemeExtension<VinylPalette> {
  const VinylPalette({
    required this.page,
    required this.grouped,
    required this.cell,
    required this.label,
    required this.secondary,
    required this.tertiary,
    required this.separator,
    required this.fill,
    required this.glass,
    required this.glassBorder,
    required this.accent,
    required this.onAccent,
    required this.disc,
    required this.groove,
    required this.red,
    this.rich = false,
  });

  /// Behind everything.
  final Color page;

  /// Behind grouped lists and forms.
  final Color grouped;

  /// A grouped list's card.
  final Color cell;

  final Color label, secondary, tertiary, separator;

  /// Gray fill of bordered buttons, switch tracks and the scrubber's track.
  final Color fill;

  /// The tab bar and the mini player.
  final Color glass, glassBorder;

  /// Play button, scrubber, switches and links. Black or white in
  /// black & white, teal in cream & teal.
  final Color accent, onAccent;

  /// The record: the vinyl, and its grooves.
  final Color disc, groove;

  final Color red;

  /// The Cream Ceramic look: sketch outlines, watercolour buttons, Nunito.
  final bool rich;

  /// The colour of hand-drawn outlines: the ink, thinned so it doesn't shout.
  Color get outline => Color.lerp(label, cell, 0.35)!;

  static const blackWhiteLight = VinylPalette(
    page: Color(0xFFFFFFFF),
    grouped: Color(0xFFF2F2F7),
    cell: Color(0xFFFFFFFF),
    label: Color(0xFF000000),
    secondary: Color(0xFF8A8A8E),
    tertiary: Color(0xFFC4C4C6),
    separator: Color(0xFFC6C6C8),
    fill: Color(0x1F767680),
    glass: Color(0xFFF7F7F9),
    glassBorder: Color(0x14000000),
    accent: Color(0xFF000000),
    onAccent: Color(0xFFFFFFFF),
    disc: Color(0xFF0B0B0B),
    groove: Color(0xFFFFFFFF),
    red: Color(0xFFFF3B30),
  );

  static const blackWhiteDark = VinylPalette(
    page: Color(0xFF000000),
    grouped: Color(0xFF000000),
    cell: Color(0xFF1C1C1E),
    label: Color(0xFFFFFFFF),
    secondary: Color(0xFF98989F),
    tertiary: Color(0xFF5A5A5F),
    separator: Color(0xFF38383A),
    fill: Color(0x3D767680),
    glass: Color(0xFF1C1C1E),
    glassBorder: Color(0x24FFFFFF),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF000000),
    disc: Color(0xFF0B0B0B),
    groove: Color(0xFFFFFFFF),
    red: Color(0xFFFF453A),
  );

  // Taken from the Timer and Browser apps.
  static const creamTealLight = VinylPalette(
    page: Color(0xFFF9F5EE),
    grouped: Color(0xFFF9F5EE),
    cell: Color(0xFFF5F0E8),
    label: Color(0xFF333333),
    secondary: Color(0x99333333),
    tertiary: Color(0x59333333),
    separator: Color(0x26333333),
    fill: Color(0xFFF0EBE0),
    glass: Color(0xFFF7F5F0),
    glassBorder: Color(0x14000000),
    accent: Color(0xFF59ABA3),
    onAccent: Color(0xFF333333),
    disc: Color(0xFF2B2B2B),
    groove: Color(0xFFFFFFFF),
    red: Color(0xFFFF3B30),
    rich: true,
  );

  static const creamTealDark = VinylPalette(
    page: Color(0xFF1B2220),
    grouped: Color(0xFF1B2220),
    cell: Color(0xFF242D2B),
    label: Color(0xFFF5F0E8),
    secondary: Color(0xFFA29C90),
    tertiary: Color(0xFF5E655F),
    separator: Color(0xFF34403D),
    fill: Color(0xFF2E3936),
    glass: Color(0xFF242D2B),
    glassBorder: Color(0x24FFFFFF),
    accent: Color(0xFF7CCBC2),
    onAccent: Color(0xFF10201D),
    disc: Color(0xFF121212),
    groove: Color(0xFFFFFFFF),
    red: Color(0xFFFF453A),
    rich: true,
  );

  static VinylPalette of(VinylStyle style, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (style) {
      VinylStyle.blackWhite => dark ? blackWhiteDark : blackWhiteLight,
      VinylStyle.creamTeal => dark ? creamTealDark : creamTealLight,
    };
  }

  @override
  VinylPalette copyWith() => this;

  @override
  VinylPalette lerp(VinylPalette? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension VinylContext on BuildContext {
  VinylPalette get palette => Theme.of(this).extension<VinylPalette>()!;
}

ThemeData buildTheme(VinylStyle style, Brightness brightness) {
  final c = VinylPalette.of(style, brightness);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.red,
    onError: Colors.white,
    surface: c.page,
    onSurface: c.label,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: c.rich ? 'Nunito' : null,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.page,
    canvasColor: c.page,
    dividerColor: c.separator,
    splashFactory: NoSplash.splashFactory,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.page,
      foregroundColor: c.label,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.accent : c.fill),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    textTheme: Typography.material2021(platform: TargetPlatform.android).black
        .apply(bodyColor: c.label, displayColor: c.label, fontFamily: c.rich ? 'Nunito' : null),
  );
}
