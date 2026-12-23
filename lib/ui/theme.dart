import 'package:flutter/material.dart';

import '../protocol.dart';

/// Brushed grey around a graphite machine. Green, amber and red speak only of
/// the state of the NAS, never of the app.
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color desk, field, ink, muted, line, good, unsure, bad;
  const Palette({
    required this.desk,
    required this.field,
    required this.ink,
    required this.muted,
    required this.line,
    required this.good,
    required this.unsure,
    required this.bad,
  });

  static const light = Palette(
    desk: Color(0xFFE3E7E9),
    field: Color(0xFFF1F4F5),
    ink: Color(0xFF1A1E21),
    muted: Color(0xFF56616A),
    line: Color(0xFFC5CCD1),
    good: Color(0xFF17713F),
    unsure: Color(0xFF855400),
    bad: Color(0xFFB3261E),
  );

  static const dark = Palette(
    desk: Color(0xFF131618),
    field: Color(0xFF1D2124),
    ink: Color(0xFFE8ECEE),
    muted: Color(0xFF9AA5AC),
    line: Color(0xFF2D3438),
    good: Color(0xFF54D68F),
    unsure: Color(0xFFF2B548),
    bad: Color(0xFFFF7D70),
  );

  Color of(Level l) => switch (l) { Level.good => good, Level.unsure => unsure, Level.bad => bad };

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;
}

/// For what is compared or copied character by character.
TextStyle mono(Palette p, {double size = 14}) =>
    TextStyle(fontFamily: 'PlexMono', fontSize: size, height: 1.5, color: p.ink);

const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Palette p, Brightness brightness) {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const label = TextStyle(fontFamily: 'Barlow', fontSize: 17, letterSpacing: 0, fontWeight: FontWeight.w600);
  const buttonSize = Size(0, 52);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));

  final base = ThemeData(
    brightness: brightness,
    fontFamily: 'Barlow',
    scaffoldBackgroundColor: p.desk,
    colorScheme: ColorScheme.fromSeed(seedColor: p.ink, brightness: brightness).copyWith(
        primary: p.ink, onPrimary: p.desk, surface: p.desk, onSurface: p.ink, outline: p.line, error: p.bad),
    extensions: [p],
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: TextStyle(
          fontFamily: 'Barlow', fontSize: 31, height: 1.12, letterSpacing: -0.4, fontWeight: FontWeight.w600, color: p.ink),
      titleMedium: TextStyle(fontFamily: 'Barlow', fontSize: 19, height: 1.25, letterSpacing: 0, fontWeight: FontWeight.w600, color: p.ink),
      bodyLarge: TextStyle(fontFamily: 'Barlow', fontSize: 17, height: 1.4, letterSpacing: 0, color: p.ink),
      bodyMedium: TextStyle(fontFamily: 'Barlow', fontSize: 16, height: 1.4, letterSpacing: 0, color: p.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.desk,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 20,
      scrolledUnderElevation: 0,
      foregroundColor: p.ink,
      titleTextStyle: TextStyle(fontFamily: 'Barlow', fontSize: 19, fontWeight: FontWeight.w600, color: p.ink),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: buttonSize, shape: shape, textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: buttonSize, shape: shape, textStyle: label, foregroundColor: p.ink, side: BorderSide(color: p.muted))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.ink, textStyle: label.copyWith(fontSize: 16))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.field,
      hintStyle: TextStyle(color: p.muted),
      errorMaxLines: 4,
      errorStyle: TextStyle(fontSize: 15, height: 1.35, color: p.bad),
      enabledBorder: border(p.muted),
      focusedBorder: border(p.ink, 2),
      errorBorder: border(p.bad),
      focusedErrorBorder: border(p.bad, 2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.field,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      titleTextStyle: TextStyle(fontFamily: 'Barlow', fontSize: 23, fontWeight: FontWeight.w600, color: p.ink),
      contentTextStyle: TextStyle(fontFamily: 'Barlow', fontSize: 17, height: 1.4, color: p.ink),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: TextStyle(fontFamily: 'Barlow', fontSize: 16, color: p.desk),
    ),
  );
}
