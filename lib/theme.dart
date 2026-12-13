import 'package:flutter/material.dart';

const kYellow = Color(0xFFFFD60A);
const kBlack = Color(0xFF000000);
const kSurface = Color(0xFF121212);
const kSurfaceHigh = Color(0xFF1E1E1E);

const kProjectColors = <Color>[
  Color(0xFFFFD60A),
  Color(0xFFFF9F0A),
  Color(0xFFFF453A),
  Color(0xFFFF2D92),
  Color(0xFFBF5AF2),
  Color(0xFF64D2FF),
  Color(0xFF30D158),
  Color(0xFFE5E5EA),
];

ThemeData buildTheme() {
  final scheme = ColorScheme.dark(
    primary: kYellow,
    onPrimary: kBlack,
    secondary: kYellow,
    onSecondary: kBlack,
    surface: kBlack,
    onSurface: Colors.white,
    surfaceContainerHighest: kSurfaceHigh,
    error: const Color(0xFFFF453A),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFF333333)),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBlack,
    canvasColor: kBlack,
    cardTheme: CardThemeData(
      color: kSurface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF262626)),
      ),
    ),
    dividerColor: const Color(0xFF262626),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kSurface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: kYellow, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kYellow,
        foregroundColor: kBlack,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kYellow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFF3A3A3A)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
        side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFF3A3A3A))),
        backgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? const Color(0xFF2A2A2A)
                : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? Colors.white
                : const Color(0xFFBDBDBD)),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: kBlack,
      indicatorColor: kYellow,
      selectedIconTheme: IconThemeData(color: kBlack),
      unselectedIconTheme: IconThemeData(color: Color(0xFF9E9E9E)),
      selectedLabelTextStyle: TextStyle(color: kYellow),
      unselectedLabelTextStyle: TextStyle(color: Color(0xFF9E9E9E)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kBlack : Colors.grey),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kYellow : kSurfaceHigh),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: kSurface),
    popupMenuTheme: const PopupMenuThemeData(color: kSurface),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: kYellow,
      linearTrackColor: kSurfaceHigh,
      circularTrackColor: kSurfaceHigh,
    ),
  );
}
