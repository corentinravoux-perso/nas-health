import 'package:flutter/material.dart';

import '../protocol.dart';

/// A dark room around a graphite machine. Green, amber and red speak only of
/// the state of the NAS; [focus] is for the keyboard, the caret and selection.
abstract final class Palette {
  static const ground = Color(0xFF0F0F0F);
  static const surface = Color(0xFF1A1A1A);
  static const raised = Color(0xFF2A2A2A);
  static const line = Color(0xFF383838);
  static const edge = Color(0xFF666666);
  static const ink = Color(0xFFF0EFEC);
  static const muted = Color(0xFFA5A49F);
  static const focus = Color(0xFF8CC4D2);
  static const good = Color(0xFF4FD68C);
  static const warning = Color(0xFFF2B84B);
  static const unknown = Color(0xFFC4C3BE);
  static const bad = Color(0xFFFF8175);

  static Color of(Level l) => switch (l) {
        Level.good => good,
        Level.warning => warning,
        Level.unknown => unknown,
        Level.problem => bad,
      };

  /// A panel that carries a state.
  static Color tint(Color c) => Color.alphaBlend(c.withValues(alpha: .035), const Color(0xFF212121));
}

/// The only spaces between things.
abstract final class Gap {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0;
}

const radius = 12.0, buttonRadius = 10.0;
const tabular = [FontFeature.tabularFigures()];

/// For what is compared or copied character by character.
const mono = TextStyle(fontFamily: 'PlexMono', fontSize: 14, height: 1.5, color: Palette.ink);

TextStyle _text(double size, double height, FontWeight weight, Color color, [double tracking = 0]) => TextStyle(
    fontFamily: 'Barlow', fontSize: size, height: height, fontWeight: weight, color: color, letterSpacing: tracking);

ThemeData buildTheme() {
  const p = Palette.ink, buttonSize = Size(48, 50);
  final label = _text(16, 1.2, FontWeight.w600, p);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(buttonRadius));

  WidgetStateProperty<BorderSide?> side(Color rest, Color disabled) => WidgetStateProperty.resolveWith((s) =>
      s.contains(WidgetState.focused)
          ? const BorderSide(color: Palette.focus, width: 2, strokeAlign: BorderSide.strokeAlignOutside)
          : BorderSide(color: s.contains(WidgetState.disabled) ? disabled : rest));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(buttonRadius), borderSide: BorderSide(color: c, width: w));

  final base = ThemeData(
    brightness: Brightness.dark,
    // The computer layout sets its own.
    visualDensity: VisualDensity.standard,
    // The default one of Flutter fades the whole page, and closing pages with it kills the Android emulator.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: OpenUpwardsPageTransitionsBuilder()}),
    fontFamily: 'Barlow',
    scaffoldBackgroundColor: Palette.ground,
    colorScheme: const ColorScheme.dark(
      primary: p,
      onPrimary: Palette.ground,
      secondary: Palette.muted,
      onSecondary: Palette.ground,
      surface: Palette.surface,
      onSurface: p,
      onSurfaceVariant: Palette.muted,
      outline: Palette.edge,
      outlineVariant: Palette.line,
      error: Palette.bad,
      onError: Palette.ground,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: _text(28, 1.15, FontWeight.w600, p, -.3),
      titleMedium: _text(18, 1.3, FontWeight.w600, p),
      bodyLarge: _text(16, 1.4, FontWeight.w400, p),
      bodyMedium: _text(15, 1.4, FontWeight.w400, Palette.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Palette.ground,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: p,
      titleSpacing: 20,
      titleTextStyle: _text(18, 1.2, FontWeight.w600, p),
    ),
    dividerTheme: const DividerThemeData(color: Palette.line, thickness: 1, space: 1),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        iconSize: const WidgetStatePropertyAll(22),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled)
            ? Palette.edge
            : s.contains(WidgetState.hovered) || s.contains(WidgetState.pressed)
                ? p
                : Palette.muted),
        side: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused) ? const BorderSide(color: Palette.focus, width: 2) : null),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: shape,
        textStyle: label,
        disabledBackgroundColor: Palette.raised,
        disabledForegroundColor: Palette.muted,
      ).copyWith(side: side(Colors.transparent, Colors.transparent)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: shape,
        textStyle: label,
        foregroundColor: p,
        disabledForegroundColor: Palette.muted,
        backgroundColor: Palette.surface,
      ).copyWith(side: side(Palette.edge, Palette.line)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: buttonSize, shape: shape, foregroundColor: p, textStyle: label)
          .copyWith(side: side(Colors.transparent, Colors.transparent)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.ground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      hintStyle: _text(16, 1.3, FontWeight.w400, Palette.muted),
      errorMaxLines: 4,
      errorStyle: _text(15, 1.35, FontWeight.w400, Palette.bad),
      enabledBorder: border(Palette.edge),
      disabledBorder: border(Palette.line),
      focusedBorder: border(Palette.focus, 2),
      errorBorder: border(Palette.bad),
      focusedErrorBorder: border(Palette.bad, 2),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Palette.focus,
      selectionColor: Palette.focus.withValues(alpha: .3),
      selectionHandleColor: Palette.focus,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) || s.contains(WidgetState.dragged) ? Palette.edge : Palette.line),
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(4),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
          color: Palette.raised, borderRadius: BorderRadius.circular(6), border: Border.all(color: Palette.line)),
      textStyle: _text(14, 1.3, FontWeight.w400, p),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.raised,
      surfaceTintColor: Colors.transparent,
      barrierColor: Palette.ground.withValues(alpha: .72),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Palette.line)),
      titleTextStyle: _text(22, 1.2, FontWeight.w600, p, -.2),
      contentTextStyle: _text(16, 1.45, FontWeight.w400, Palette.muted),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    ),
  );
}

/// A button for what cannot be undone.
final dangerButton = FilledButton.styleFrom(backgroundColor: Palette.bad, foregroundColor: Palette.ground);

/// The one container: a flat panel, plain or tinted by a state.
class Panel extends StatelessWidget {
  final Widget child;
  final Color? state;
  final EdgeInsets padding;
  const Panel({super.key, required this.child, this.state, this.padding = const EdgeInsets.all(Gap.l)});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: state == null ? Palette.surface : Palette.tint(state!),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: state?.withValues(alpha: .35) ?? Palette.line),
        ),
        child: child,
      );
}
