import 'package:flutter/material.dart';

/// Direction 3 색 토큰 (direction-3-spec.md §1). 라이트 = Day, 다크 = Night watch.
/// M3 [ColorScheme] 에 없는 값(text-3, status-*, night-shade)까지 한곳에 둔다.
@immutable
class DorosColors extends ThemeExtension<DorosColors> {
  const DorosColors({
    required this.bg,
    required this.surface,
    required this.surfaceDim,
    required this.surfaceSunk,
    required this.nav,
    required this.line,
    required this.lineStrong,
    required this.text,
    required this.text2,
    required this.text3,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.ok,
    required this.warn,
    required this.error,
    required this.nightShade,
  });

  static const light = DorosColors(
    bg: Color(0xFFF7F6F2),
    surface: Color(0xFFFFFFFF),
    surfaceDim: Color(0xFFEFEDE7),
    surfaceSunk: Color(0xFFE9E7E0),
    nav: Color(0xFFF1EFEA),
    line: Color(0xFFE2DFD7),
    lineStrong: Color(0xFFCFCBC1),
    text: Color(0xFF17191C),
    text2: Color(0xFF5C6168),
    text3: Color(0xFF8E9298),
    accent: Color(0xFF1F4FBF),
    accentSoft: Color(0xFFE6ECF8),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF1E7F4A),
    warn: Color(0xFF9A5B00),
    error: Color(0xFFBF3328),
    nightShade: Color(0x0E17191C), // rgba(23,25,28,.055)
  );

  static const dark = DorosColors(
    bg: Color(0xFF0F1012),
    surface: Color(0xFF17181B),
    surfaceDim: Color(0xFF1C1E21),
    surfaceSunk: Color(0xFF202226),
    nav: Color(0xFF141517),
    line: Color(0xFF26282C),
    lineStrong: Color(0xFF34373C),
    text: Color(0xFFECEAE4),
    text2: Color(0xFFA3A6AB),
    text3: Color(0xFF6F7378),
    accent: Color(0xFF9DB7F5),
    accentSoft: Color(0xFF1D2638),
    onAccent: Color(0xFF0F1830),
    ok: Color(0xFF6FCB94),
    warn: Color(0xFFE3B05A),
    error: Color(0xFFEE8A7F),
    nightShade: Color(0x09FFFFFF), // rgba(255,255,255,.035)
  );

  final Color bg;
  final Color surface;
  final Color surfaceDim;
  final Color surfaceSunk;
  final Color nav;
  final Color line;
  final Color lineStrong;
  final Color text;
  final Color text2;
  final Color text3;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color ok;
  final Color warn;
  final Color error;
  final Color nightShade;

  @override
  DorosColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceDim,
    Color? surfaceSunk,
    Color? nav,
    Color? line,
    Color? lineStrong,
    Color? text,
    Color? text2,
    Color? text3,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? ok,
    Color? warn,
    Color? error,
    Color? nightShade,
  }) =>
      DorosColors(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surfaceDim: surfaceDim ?? this.surfaceDim,
        surfaceSunk: surfaceSunk ?? this.surfaceSunk,
        nav: nav ?? this.nav,
        line: line ?? this.line,
        lineStrong: lineStrong ?? this.lineStrong,
        text: text ?? this.text,
        text2: text2 ?? this.text2,
        text3: text3 ?? this.text3,
        accent: accent ?? this.accent,
        accentSoft: accentSoft ?? this.accentSoft,
        onAccent: onAccent ?? this.onAccent,
        ok: ok ?? this.ok,
        warn: warn ?? this.warn,
        error: error ?? this.error,
        nightShade: nightShade ?? this.nightShade,
      );

  @override
  DorosColors lerp(ThemeExtension<DorosColors>? other, double t) {
    if (other is! DorosColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return DorosColors(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surfaceDim: l(surfaceDim, other.surfaceDim),
      surfaceSunk: l(surfaceSunk, other.surfaceSunk),
      nav: l(nav, other.nav),
      line: l(line, other.line),
      lineStrong: l(lineStrong, other.lineStrong),
      text: l(text, other.text),
      text2: l(text2, other.text2),
      text3: l(text3, other.text3),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      onAccent: l(onAccent, other.onAccent),
      ok: l(ok, other.ok),
      warn: l(warn, other.warn),
      error: l(error, other.error),
      nightShade: l(nightShade, other.nightShade),
    );
  }
}

/// 글자 크기 (§2). Pretendard 만, 숫자는 모두 고정폭 숫자(tnum). 색은 쓰는 곳에서 [DorosColors] 로 준다.
abstract final class DorosType {
  static const _family = 'Pretendard';
  static const tnum = [FontFeature.tabularFigures()];

  /// CSS 와 같은 줄 간격 배분 (위아래 반씩)
  static const _even = TextLeadingDistribution.even;

  /// 선박 시각 HH:MM 96/96 600 −4.5%
  static const display = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 96,
      height: 1.0,
      fontWeight: FontWeight.w600,
      letterSpacing: -4.32,
      fontFeatures: tnum);

  /// 초 28/28 500 −2%
  static const seconds = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 28,
      height: 1.0,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.56,
      fontFeatures: tnum);

  /// 화면 제목 28/34 600 −2%
  static const headline = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 28,
      height: 34 / 28,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.56);

  /// 앱바·시트 제목 20/26 600 −1.5%
  static const title = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 20,
      height: 26 / 20,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3);

  /// "UTC+9" 선택기 17/22 600 −1%
  static const zone = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 17,
      height: 22 / 17,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.17,
      fontFeatures: tnum);

  /// 섹션 제목 16/22 600
  static const titleS = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 16,
      height: 22 / 16,
      letterSpacing: -0.08,
      fontWeight: FontWeight.w600);

  /// 목록 본문 15/22 500
  static const bodyM = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 15,
      height: 22 / 15,
      letterSpacing: -0.075,
      fontWeight: FontWeight.w500);

  /// 문단 15/22 400
  static const body = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 15,
      height: 22 / 15,
      letterSpacing: -0.075,
      fontWeight: FontWeight.w400);

  /// 라벨 13/18 500
  static const label = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 13,
      height: 18 / 13,
      letterSpacing: -0.065,
      fontWeight: FontWeight.w500);

  /// 보조 12/16 400
  static const caption = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 12,
      height: 16 / 12,
      letterSpacing: -0.06,
      fontWeight: FontWeight.w400);

  /// 타임라인 D값 26/30 600 −3%
  static const timelineD = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 26,
      height: 30 / 26,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.78,
      fontFeatures: tnum);

  /// 상태 줄 14/20 500
  static const status = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 14,
      height: 20 / 14,
      letterSpacing: -0.07,
      fontWeight: FontWeight.w500);

  /// 버튼 14 600 (높이 40) · 큰 버튼 15 600 (높이 52)
  static const button = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 14,
      height: 20 / 14,
      letterSpacing: -0.07,
      fontWeight: FontWeight.w600);
  static const buttonL = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 15,
      height: 22 / 15,
      letterSpacing: -0.075,
      fontWeight: FontWeight.w600);

  /// 탭 라벨 11.5/14 500 (선택 600)
  static const tab = TextStyle(
      fontFamily: _family,
      leadingDistribution: _even,
      fontSize: 11.5,
      height: 14 / 11.5,
      letterSpacing: -0.058,
      fontWeight: FontWeight.w500);
}

/// 간격 (§3): 2 · 4 · 8 · 12 · 16 · 20 · 24 · 28 · 32 · 36 · 48. 화면 여백 24.
abstract final class DorosSpace {
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s28 = 28;
  static const double s32 = 32;
  static const double s36 = 36;
  static const double s48 = 48;

  /// 화면 좌우 여백
  static const double margin = 24;
}

/// 모서리 (§3). 박스가 아닌 것에는 모서리가 없다.
abstract final class DorosRadii {
  static const double field = 6;
  static const double code = 12;
  static const double sheet = 28;
  static const double fab = 16;
  static const double widget = 24;
}

extension DorosThemeContext on BuildContext {
  DorosColors get doros =>
      Theme.of(this).extension<DorosColors>() ?? DorosColors.light;
}

/// [DorosColors] → M3 테마 (고정 색, 동적 색 없음 — 상태 색이 늘 같게)
ThemeData buildDorosTheme(Brightness brightness) {
  final c =
      brightness == Brightness.dark ? DorosColors.dark : DorosColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    secondaryContainer: c.accentSoft,
    onSecondaryContainer: c.accent,
    error: c.error,
    onError: c.onAccent,
    surface: c.bg,
    onSurface: c.text,
    onSurfaceVariant: c.text2,
    surfaceContainerLowest: c.surface,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.nav,
    surfaceContainerHigh: c.surfaceDim,
    surfaceContainerHighest: c.surfaceSunk,
    outline: c.lineStrong,
    outlineVariant: c.line,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: 'Pretendard',
    scaffoldBackgroundColor: c.bg,
    extensions: [c],
  );
  return base.copyWith(
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: DorosType.title.copyWith(color: c.text),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: const Color(0x6B0F1012), // rgba(15,16,18,.42)
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(DorosRadii.sheet)),
      ),
    ),
    // .btn: 높이 40 · 모서리 20 · 좌우 20 · 14/600 (.btn-text 좌우 12, .btn-outline 1px line-strong)
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        disabledBackgroundColor: c.surfaceSunk,
        disabledForegroundColor: c.text3,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: DorosType.button,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: const StadiumBorder(),
        side: BorderSide(color: c.lineStrong),
        foregroundColor: c.text,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: DorosType.button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: DorosType.button,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DorosRadii.field),
        borderSide: BorderSide(color: c.lineStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(DorosRadii.field),
        borderSide: BorderSide(color: c.lineStrong),
      ),
      labelStyle: DorosType.body.copyWith(color: c.text2),
      hintStyle: DorosType.body.copyWith(color: c.text3),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.accentSoft,
      foregroundColor: c.text,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DorosRadii.fab)),
    ),
    // .sw: 52×32, 켜짐 accent + 24 on-accent, 꺼짐 surface-sunk + 2px line-strong + 16 text-3
    switchTheme: SwitchThemeData(
      thumbIcon: WidgetStateProperty.all(null),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? c.accent : c.surfaceSunk),
      thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? c.onAccent : c.text3),
      trackOutlineColor: WidgetStateProperty.resolveWith((st) =>
          st.contains(WidgetState.selected)
              ? Colors.transparent
              : c.lineStrong),
      trackOutlineWidth: WidgetStateProperty.all(2),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: DorosSpace.margin),
      titleTextStyle: DorosType.bodyM.copyWith(color: c.text),
      subtitleTextStyle:
          DorosType.label.copyWith(color: c.text2, fontWeight: FontWeight.w400),
      iconColor: c.text2,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.text,
      contentTextStyle: DorosType.body.copyWith(color: c.bg),
    ),
  );
}
