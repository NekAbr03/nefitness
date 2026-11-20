import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Точная палитра Android 12+ (Material You).
///
/// В отличие от `ColorScheme.fromSeed`, здесь используются реальные тона
/// системных accent/neutral-палитр, которые видит Google Photos и другие
/// приложения. Цвета не «пересчитываются» из одного seed.
class WallpaperPalette {
  const WallpaperPalette({required this.light, required this.dark});

  final ColorScheme light;
  final ColorScheme dark;
}

class WallpaperTheme {
  const WallpaperTheme._();

  static const MethodChannel _channel = MethodChannel('nefitness/theme');

  static WallpaperPalette? _cache;

  static Future<WallpaperPalette?> palette() async {
    if (_cache != null) return _cache;
    try {
      final colors = await _channel.invokeListMethod<int>('dynamicPalette');
      if (colors == null || colors.length != 65) return null;
      _cache = WallpaperPalette(
        light: _scheme(colors, Brightness.light),
        dark: _scheme(colors, Brightness.dark),
      );
      return _cache;
    } catch (_) {
      return null;
    }
  }

  /// Повторяет маппинг dynamic_color для старых ролей и добавляет
  /// surfaceContainer* из системной neutral-палитры.
  static ColorScheme _scheme(List<int> colors, Brightness brightness) {
    final palette = CorePalette.fromList(colors);
    // ignore: deprecated_member_use
    final scheme = brightness == Brightness.light
        // ignore: deprecated_member_use
        ? Scheme.lightFromCorePalette(palette)
        // ignore: deprecated_member_use
        : Scheme.darkFromCorePalette(palette);
    final base = ColorScheme.fromSeed(
      seedColor: Color(scheme.primary),
      brightness: brightness,
    );
    final isLight = brightness == Brightness.light;
    final neutral = palette.neutral;
    final neutralVariant = palette.neutralVariant;

    return base.copyWith(
      primary: Color(scheme.primary),
      onPrimary: Color(scheme.onPrimary),
      primaryContainer: Color(scheme.primaryContainer),
      onPrimaryContainer: Color(scheme.onPrimaryContainer),
      secondary: Color(scheme.secondary),
      onSecondary: Color(scheme.onSecondary),
      secondaryContainer: Color(scheme.secondaryContainer),
      onSecondaryContainer: Color(scheme.onSecondaryContainer),
      tertiary: Color(scheme.tertiary),
      onTertiary: Color(scheme.onTertiary),
      tertiaryContainer: Color(scheme.tertiaryContainer),
      onTertiaryContainer: Color(scheme.onTertiaryContainer),
      error: Color(scheme.error),
      onError: Color(scheme.onError),
      errorContainer: Color(scheme.errorContainer),
      onErrorContainer: Color(scheme.onErrorContainer),
      outline: Color(neutralVariant.get(isLight ? 50 : 60)),
      outlineVariant: Color(neutralVariant.get(isLight ? 80 : 30)),
      surface: Color(neutral.get(isLight ? 98 : 6)),
      onSurface: Color(neutral.get(isLight ? 10 : 90)),
      onSurfaceVariant: Color(neutralVariant.get(isLight ? 30 : 80)),
      inverseSurface: Color(neutral.get(isLight ? 20 : 90)),
      onInverseSurface: Color(neutral.get(isLight ? 95 : 20)),
      inversePrimary: Color(palette.primary.get(isLight ? 80 : 40)),
      surfaceTint: Color(scheme.primary),
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
      surfaceContainerLowest: Color(neutral.get(isLight ? 100 : 4)),
      surfaceContainerLow: Color(neutral.get(isLight ? 96 : 10)),
      surfaceContainer: Color(neutral.get(isLight ? 94 : 12)),
      surfaceContainerHigh: Color(neutral.get(isLight ? 92 : 17)),
      surfaceContainerHighest: Color(neutral.get(isLight ? 90 : 22)),
      surfaceDim: Color(neutral.get(isLight ? 87 : 6)),
      surfaceBright: Color(neutral.get(isLight ? 98 : 24)),
    );
  }
}
