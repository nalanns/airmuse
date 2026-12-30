import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const amber = Color(0xFFFFB547);
const teal = Color(0xFF4FD1C5);
const coral = Color(0xFFFF8A6B);
const ink = Color(0xFF13151D);
const card = Color(0xFF1E2130);
const line = Color(0xFF3A3F58);
const muted = Color(0xFFA3A9B8);
const light = Color(0xFFEEF0F5);

const noteColors = [
  Color(0xFFC59BFF),
  Color(0xFF8FA8FF),
  Color(0xFF5EC8F2),
  teal,
  Color(0xFF8FDB7C),
  Color(0xFFFFC857),
  coral,
];

const _body = 'DM Sans';
const _heading = 'Rubik';

TextStyle heading(double size, {Color color = light, FontWeight weight = FontWeight.w600}) =>
    TextStyle(
      fontFamily: _heading,
      fontSize: size,
      height: 1.1,
      fontWeight: weight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

ThemeData buildTheme() {
  final colors = ColorScheme.fromSeed(
    seedColor: amber,
    brightness: Brightness.dark,
    primary: amber,
    onPrimary: ink,
    surface: ink,
    onSurface: light,
    error: const Color(0xFFFF7A6B),
  );
  const buttonText = TextStyle(fontFamily: _body, fontSize: 18, fontWeight: FontWeight.w700);
  final corners = BorderRadius.circular(18);
  return ThemeData(
    colorScheme: colors,
    fontFamily: _body,
    scaffoldBackgroundColor: ink,
    appBarTheme: const AppBarTheme(systemOverlayStyle: SystemUiOverlayStyle.light),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(60),
        textStyle: buttonText,
        shape: RoundedRectangleBorder(borderRadius: corners),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: muted,
        minimumSize: const Size.fromHeight(48),
        textStyle: buttonText.copyWith(fontSize: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      labelStyle: const TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      border: OutlineInputBorder(borderRadius: corners, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: corners,
        borderSide: const BorderSide(color: amber, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: ink,
      indicatorColor: amber,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? ink : muted),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: _body,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: states.contains(WidgetState.selected) ? light : muted,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: card,
      showDragHandle: true,
      dragHandleColor: line,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: light,
      contentTextStyle: buttonText.copyWith(fontSize: 16, color: ink),
      shape: RoundedRectangleBorder(borderRadius: corners),
    ),
  );
}
