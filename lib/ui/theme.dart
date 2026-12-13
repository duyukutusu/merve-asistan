import 'package:material_ui/material_ui.dart';

/// Duyu Kutusu renkleri (fiyat listesindeki yosun yeşili ve bal sarısı).
abstract final class Palette {
  /// Ana renk: düğmeler, seçili menü, seans blokları.
  static const yosun = Color(0xFF3F6045);

  /// Yosunun açığı: seçili arka planlar, bugün sütunu.
  static const adacayi = Color(0xFFDCE7D6);

  /// Ekran zemini (hafif yeşile çalan kâğıt).
  static const zemin = Color(0xFFF2F4EE);

  /// Paneller.
  static const kagit = Color(0xFFFFFFFF);

  /// Panel kenarları ve çizgiler.
  static const cizgi = Color(0xFFDDE2D6);

  /// Değerlendirme randevuları ve "şimdi" çizgisi.
  static const bal = Color(0xFFD99A2B);
  static const balAcik = Color(0xFFF8EBD0);

  /// Borç, eksik belge, gelmedi.
  static const gul = Color(0xFFAE4436);
  static const gulAcik = Color(0xFFF6E2DD);

  /// Metin.
  static const murekkep = Color(0xFF1E2921);
  static const soluk = Color(0xFF5E6B60);
}

const appFont = 'PlusJakartaSans';

/// Para ve saat sütunları alt alta hizalansın.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme() {
  const cs = ColorScheme(
    brightness: Brightness.light,
    primary: Palette.yosun,
    onPrimary: Colors.white,
    primaryContainer: Palette.adacayi,
    onPrimaryContainer: Palette.murekkep,
    secondary: Palette.yosun,
    onSecondary: Colors.white,
    secondaryContainer: Palette.adacayi,
    onSecondaryContainer: Palette.murekkep,
    tertiary: Palette.bal,
    onTertiary: Palette.murekkep,
    tertiaryContainer: Palette.balAcik,
    onTertiaryContainer: Palette.murekkep,
    error: Palette.gul,
    onError: Colors.white,
    errorContainer: Palette.gulAcik,
    onErrorContainer: Palette.murekkep,
    surface: Palette.zemin,
    onSurface: Palette.murekkep,
    onSurfaceVariant: Palette.soluk,
    surfaceContainerLowest: Palette.kagit,
    surfaceContainerLow: Color(0xFFF7F8F4),
    surfaceContainer: Palette.kagit,
    surfaceContainerHigh: Palette.kagit,
    surfaceContainerHighest: Color(0xFFE7EBE2),
    outline: Color(0xFF8C978D),
    outlineVariant: Palette.cizgi,
  );

  final base = ThemeData(
    colorScheme: cs,
    fontFamily: appFont,
    scaffoldBackgroundColor: Palette.zemin,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );

  final t = base.textTheme;
  final text = t
      .copyWith(
        headlineMedium: t.headlineMedium?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          height: 1.15,
        ),
        titleLarge: t.titleLarge?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: t.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        titleSmall: t.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 1.45),
        bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
        bodySmall: t.bodySmall?.copyWith(fontSize: 13, color: Palette.soluk),
        labelLarge: t.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      )
      .apply(bodyColor: Palette.murekkep, displayColor: Palette.murekkep);

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
  const buttonSize = Size(48, 48);

  return base.copyWith(
    textTheme: text,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.zemin,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: Palette.murekkep,
    ),
    dividerTheme: const DividerThemeData(color: Palette.cizgi, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: buttonShape,
        padding: buttonPadding,
        minimumSize: buttonSize,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonShape,
        padding: buttonPadding,
        minimumSize: buttonSize,
        side: const BorderSide(color: Palette.cizgi),
        foregroundColor: Palette.murekkep,
        backgroundColor: Palette.kagit,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: buttonShape,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        minimumSize: buttonSize,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: buttonSize),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Palette.kagit,
        selectedBackgroundColor: Palette.adacayi,
        side: const BorderSide(color: Palette.cizgi),
        minimumSize: const Size(0, 44),
        textStyle: const TextStyle(
          fontFamily: appFont,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: Palette.yosun,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Palette.kagit,
      side: const BorderSide(color: Palette.cizgi),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(
        fontFamily: appFont,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: Palette.murekkep,
      ),
    ),
    cardTheme: CardThemeData(
      color: Palette.kagit,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Palette.cizgi),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.kagit,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: text.titleLarge,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.kagit,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.kagit,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.cizgi),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.cizgi),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Palette.yosun, width: 2),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      minVerticalPadding: 12,
      contentPadding: EdgeInsets.symmetric(horizontal: 20),
      titleTextStyle: TextStyle(
        fontFamily: appFont,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: Palette.murekkep,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: appFont,
        fontSize: 13,
        color: Palette.soluk,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : null,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.murekkep,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Palette.kagit,
      indicatorColor: Palette.adacayi,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
          fontFamily: appFont,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
