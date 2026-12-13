import 'package:flutter/material.dart';

/// 재난톡 디자인 시스템 (2026)
///
/// 색상, 타이포그래피, 간격, 테두리 반경, 아이콘 크기, 불투명도를
/// 중앙에서 관리합니다. 모든 UI 파일은 이 파일의 상수와 테마를 사용해야 합니다.

// ---------------------------------------------------------------------------
// 색상 시스템
// ---------------------------------------------------------------------------

/// 브랜드 시드 색상
const Color kSeedColor = Color(0xFFE53935);

/// 시맨틱 색상 (테마 독립적 — 긴급/상태 전용)
class JColors {
  JColors._();

  // 긴급/위험
  static const Color emergency = Color(0xFFD32F2F);
  static const Color emergencyLight = Color(0xFFFFCDD2);
  static const Color emergencyDark = Color(0xFFB71C1C);
  static const Color emergencyOnLight = Color(0xFF8B0000);

  // 상태
  static const Color warning = Color(0xFFE65100);
  static const Color caution = Color(0xFFF9A825); // 핸드셰이크 대기, 릴레이 진행 중
  static const Color connected = Color(0xFF2E7D32);
  static const Color disconnected = Color(0xFF757575);
  static const Color searching = Color(0xFF1565C0);

  // 아바타 팔레트 (피어 ID 해시 기반)
  static const List<Color> avatarPalette = [
    Color(0xFF1565C0), // blue
    Color(0xFFC62828), // red
    Color(0xFF2E7D32), // green
    Color(0xFFE65100), // orange
    Color(0xFF6A1B9A), // purple
    Color(0xFF00695C), // teal
    Color(0xFF283593), // indigo
    Color(0xFFAD1457), // pink
  ];

  /// 피어 ID 해시 기반 아바타 색상
  static Color avatarColor(String id) {
    return avatarPalette[id.hashCode.abs() % avatarPalette.length];
  }

  /// Returns [color], lightened or darkened just enough to reach
  /// [minContrast] (WCAG ratio) against [background].
  ///
  /// The status colors above are tuned for light surfaces; on dark surfaces
  /// several of them (searching, connected, disconnected) fall below 4.5:1
  /// for small text. The hue is kept so the state color stays recognizable.
  static Color legibleOn(
    Color color,
    Color background, {
    double minContrast = 4.5,
  }) {
    final bgLum = background.computeLuminance();
    double contrast(Color c) {
      final l = c.computeLuminance();
      final hi = l > bgLum ? l : bgLum;
      final lo = l > bgLum ? bgLum : l;
      return (hi + 0.05) / (lo + 0.05);
    }

    if (contrast(color) >= minContrast) return color;
    final target = bgLum < 0.5 ? Colors.white : Colors.black;
    for (var t = 0.1; t < 1.0; t += 0.1) {
      final candidate = Color.lerp(color, target, t)!;
      if (contrast(candidate) >= minContrast) return candidate;
    }
    return target;
  }
}

// ---------------------------------------------------------------------------
// 간격 시스템 (8pt 그리드)
// ---------------------------------------------------------------------------

class JSpacing {
  JSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double xsm = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;
  static const double massive = 64;
}

// ---------------------------------------------------------------------------
// 테두리 반경
// ---------------------------------------------------------------------------

class JRadius {
  JRadius._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 24;
  static const double bubble = 18;
  static const double bubbleTail = 4;
}

// ---------------------------------------------------------------------------
// 텍스트 스타일 (한국어 최적화)
// ---------------------------------------------------------------------------

class JTextStyle {
  JTextStyle._();

  // 헤딩
  static const TextStyle displayLarge = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.bold,
    height: 1.3,
    letterSpacing: -0.5,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.bold,
    height: 1.3,
  );

  static const TextStyle titleLarge = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  static const TextStyle titleMedium = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  // 본문
  static const TextStyle bodyLarge = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.normal,
    height: 1.5,
  );

  static const TextStyle bodyLargeSemibold = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.normal,
    height: 1.5,
  );

  static const TextStyle bodyMediumSemibold = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.5,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.normal,
    height: 1.4,
  );

  static const TextStyle bodySmallSemibold = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  // 본문 (넓은 줄 간격 — 법적/설명 텍스트용)
  static const TextStyle bodyMediumLoose = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.normal,
    height: 1.7,
  );

  // 캡션 / 라벨
  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.normal,
    height: 1.3,
  );

  static const TextStyle label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const TextStyle micro = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.normal,
    height: 1.2,
  );
}

// ---------------------------------------------------------------------------
// 아이콘 크기
// ---------------------------------------------------------------------------

class JIconSize {
  JIconSize._();

  static const double xs = 14;
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double display = 64;
}

// ---------------------------------------------------------------------------
// 불투명도
// ---------------------------------------------------------------------------

class JOpacity {
  JOpacity._();

  static const double subtle = 0.08;
  static const double faint = 0.15;
  static const double disabled = 0.25;
  static const double muted = 0.35;
  static const double medium = 0.5;
  static const double hint = 0.55;
  static const double secondary = 0.6;
  static const double elevated = 0.7;
  static const double high = 0.85;
}

// ---------------------------------------------------------------------------
// 애니메이션 지속 시간
// ---------------------------------------------------------------------------

class JDuration {
  JDuration._();

  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 350);
}

// ---------------------------------------------------------------------------
// 테마 빌더
// ---------------------------------------------------------------------------

ThemeData buildLightTheme() => _buildTheme(Brightness.light);
ThemeData buildDarkTheme() => _buildTheme(Brightness.dark);

ThemeData _buildTheme(Brightness brightness) {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: kSeedColor,
    brightness: brightness,
  );

  return ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,

    // JTextStyle → ThemeData.textTheme 연결
    textTheme: TextTheme(
      displayLarge: JTextStyle.displayLarge,
      displayMedium: JTextStyle.displayMedium,
      titleLarge: JTextStyle.titleLarge,
      titleMedium: JTextStyle.titleMedium,
      bodyLarge: JTextStyle.bodyLarge,
      bodyMedium: JTextStyle.bodyMedium,
      bodySmall: JTextStyle.bodySmall,
      labelLarge: JTextStyle.label,
      labelSmall: JTextStyle.caption,
    ),

    appBarTheme: AppBarTheme(
      centerTitle: false,
      titleTextStyle: JTextStyle.titleMedium.copyWith(
        color: colorScheme.onSurface,
      ),
    ),

    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(JRadius.md),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: JSpacing.xl,
          vertical: JSpacing.md,
        ),
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JRadius.pill),
        borderSide: BorderSide.none,
      ),
      filled: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: JSpacing.lg,
        vertical: JSpacing.md,
      ),
    ),

    navigationBarTheme: NavigationBarThemeData(
      labelTextStyle: WidgetStateProperty.all(JTextStyle.caption),
    ),

    dividerTheme: const DividerThemeData(space: 1),

    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
    ),
  );
}
