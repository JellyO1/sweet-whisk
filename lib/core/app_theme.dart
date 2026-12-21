import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static const String bodyFont = 'DMSans';
  static const String displayFont = 'Fraunces';

  static final ThemeData light = _buildLight();

  static ThemeData _buildLight() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.cocoa,
      brightness: Brightness.light,
    );
    final scheme = baseScheme.copyWith(
      primary: AppColors.cocoa,
      onPrimary: AppColors.ivory,
      primaryContainer: AppColors.creamDeep,
      onPrimaryContainer: AppColors.cocoa,
      secondary: AppColors.sage,
      onSecondary: AppColors.white,
      secondaryContainer: AppColors.sageLight,
      onSecondaryContainer: AppColors.sageDark,
      tertiary: AppColors.honey,
      onTertiary: AppColors.white,
      tertiaryContainer: AppColors.honeyLight,
      onTertiaryContainer: AppColors.cocoa,
      error: AppColors.terracotta,
      onError: AppColors.white,
      errorContainer: AppColors.terracottaLight,
      onErrorContainer: AppColors.cocoa,
      surface: AppColors.ivory,
      onSurface: AppColors.cocoa,
      onSurfaceVariant: AppColors.muted,
      surfaceContainerLowest: AppColors.ivory,
      surfaceContainerLow: AppColors.ivory,
      surfaceContainer: AppColors.cream,
      surfaceContainerHigh: AppColors.cream,
      surfaceContainerHighest: AppColors.creamDeep,
      outline: AppColors.lineStrong,
      outlineVariant: AppColors.line,
      shadow: AppColors.cocoa,
      scrim: AppColors.cocoa,
      inverseSurface: AppColors.cocoa,
      onInverseSurface: AppColors.ivory,
      inversePrimary: AppColors.cream,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.cream,
      fontFamily: bodyFont,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,
    );

    final body = base.textTheme
        .apply(
          fontFamily: bodyFont,
          bodyColor: AppColors.cocoa,
          displayColor: AppColors.cocoa,
        )
        .copyWith(
          displayLarge: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 44,
            height: 1.05,
            letterSpacing: -0.6,
            color: AppColors.cocoa,
          ),
          displayMedium: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 36,
            height: 1.08,
            letterSpacing: -0.4,
            color: AppColors.cocoa,
          ),
          displaySmall: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 32,
            height: 1.1,
            letterSpacing: -0.3,
            color: AppColors.cocoa,
          ),
          headlineLarge: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 28,
            height: 1.15,
            color: AppColors.cocoa,
          ),
          headlineMedium: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 24,
            height: 1.18,
            color: AppColors.cocoa,
          ),
          headlineSmall: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 21,
            height: 1.2,
            color: AppColors.cocoa,
          ),
          titleLarge: const TextStyle(
            fontFamily: displayFont,
            fontWeight: FontWeight.w600,
            fontSize: 20,
            height: 1.2,
            color: AppColors.cocoa,
          ),
          titleMedium: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w600,
            fontSize: 16,
            height: 1.3,
            color: AppColors.cocoa,
          ),
          titleSmall: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w600,
            fontSize: 14,
            height: 1.3,
            color: AppColors.cocoa,
          ),
          bodyLarge: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w400,
            fontSize: 16,
            height: 1.45,
            color: AppColors.cocoa,
          ),
          bodyMedium: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w400,
            fontSize: 14,
            height: 1.45,
            color: AppColors.cocoa,
          ),
          bodySmall: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w400,
            fontSize: 12.5,
            height: 1.4,
            color: AppColors.muted,
          ),
          labelLarge: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: 0.1,
            color: AppColors.cocoa,
          ),
          labelMedium: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w600,
            fontSize: 12.5,
            letterSpacing: 0.2,
            color: AppColors.cocoa,
          ),
          labelSmall: const TextStyle(
            fontFamily: bodyFont,
            fontWeight: FontWeight.w700,
            fontSize: 10.5,
            letterSpacing: 1.6,
            color: AppColors.muted,
          ),
        );

    return base.copyWith(
      textTheme: body,
      primaryTextTheme: body,
      iconTheme: const IconThemeData(color: AppColors.cocoa, size: 22),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.cocoa,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        iconTheme: const IconThemeData(color: AppColors.cocoa, size: 24),
        actionsIconTheme: const IconThemeData(color: AppColors.cocoa, size: 24),
        titleTextStyle: const TextStyle(
          fontFamily: displayFont,
          fontWeight: FontWeight.w600,
          fontSize: 23,
          height: 1.15,
          color: AppColors.cocoa,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: AppColors.ivory,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.line, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.ivory,
        isDense: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        labelStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.muted,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.sageDark,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          fontFamily: bodyFont,
          color: AppColors.muted.withValues(alpha: 0.7),
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
        ),
        helperStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.muted,
          fontSize: 12.5,
          height: 1.35,
        ),
        helperMaxLines: 3,
        errorStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.terracotta,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
        errorMaxLines: 3,
        prefixIconColor: AppColors.muted,
        suffixIconColor: AppColors.muted,
        suffixStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.muted,
          fontWeight: FontWeight.w600,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.lineStrong, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.sage, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.terracotta, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.terracotta, width: 1.8),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.line.withValues(alpha: 0.7)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.lineStrong.withValues(alpha: 0.7);
            }
            return AppColors.cocoa;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.muted;
            }
            return AppColors.ivory;
          }),
          overlayColor: WidgetStateProperty.all(
            AppColors.ivory.withValues(alpha: 0.08),
          ),
          minimumSize: WidgetStateProperty.all(const Size(64, 50)),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
              letterSpacing: 0.1,
            ),
          ),
          elevation: WidgetStateProperty.all(0),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return AppColors.mutedLight;
            return AppColors.cocoa;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.ivory.withValues(alpha: 0.5);
            }
            return AppColors.ivory;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return const BorderSide(color: AppColors.line);
            }
            return const BorderSide(color: AppColors.cocoa, width: 1.1);
          }),
          minimumSize: WidgetStateProperty.all(const Size(64, 50)),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return AppColors.mutedLight;
            return AppColors.cocoa;
          }),
          minimumSize: WidgetStateProperty.all(const Size(48, 44)),
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontFamily: bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.cocoa,
        foregroundColor: AppColors.ivory,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedTextStyle: const TextStyle(
          fontFamily: bodyFont,
          fontWeight: FontWeight.w600,
          fontSize: 14.5,
          letterSpacing: 0.1,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 72,
        indicatorColor: AppColors.sageLight,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.cocoa : AppColors.muted,
            size: 23,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: bodyFont,
            fontSize: 11,
            height: 1.2,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.cocoa : AppColors.muted,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.cocoa,
        contentTextStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.ivory,
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w500,
        ),
        actionTextColor: AppColors.cream,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 2,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
          fontFamily: displayFont,
          fontWeight: FontWeight.w600,
          fontSize: 22,
          height: 1.2,
          color: AppColors.cocoa,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 14.5,
          height: 1.45,
          color: AppColors.cocoaSoft,
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.ivory,
        modalBackgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.ivory,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        headerBackgroundColor: AppColors.cocoa,
        headerForegroundColor: AppColors.ivory,
        headerHeadlineStyle: const TextStyle(
          fontFamily: displayFont,
          fontWeight: FontWeight.w600,
          fontSize: 28,
          color: AppColors.ivory,
        ),
        headerHelpStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.cream,
        ),
        dividerColor: AppColors.line,
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return AppColors.mutedLight.withValues(alpha: 0.6);
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.ivory;
          }
          return AppColors.cocoa;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.cocoa;
          return Colors.transparent;
        }),
        todayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.ivory;
          return AppColors.sageDark;
        }),
        todayBorder: const BorderSide(color: AppColors.sage, width: 1.2),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.ivory;
          return AppColors.cocoa;
        }),
        yearBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.cocoa;
          return Colors.transparent;
        }),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.sage,
        linearTrackColor: AppColors.creamDeep,
        circularTrackColor: AppColors.creamDeep,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.cocoa,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(
          fontFamily: bodyFont,
          color: AppColors.ivory,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        waitDuration: const Duration(milliseconds: 500),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.sageDark,
        selectionColor: AppColors.sageLight,
        selectionHandleColor: AppColors.sage,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.cocoa,
        textColor: AppColors.cocoa,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        minVerticalPadding: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.cocoa,
        ),
        subtitleTextStyle: const TextStyle(
          fontFamily: bodyFont,
          fontSize: 13,
          height: 1.35,
          color: AppColors.muted,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.sage;
          return AppColors.muted;
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.ivory;
          return AppColors.ivory;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return AppColors.sage;
          return AppColors.lineStrong;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
