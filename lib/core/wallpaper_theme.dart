import 'package:flutter/services.dart';

/// Системная палитра Android 12+ (Material You).
///
/// Плагин `dynamic_color` тянет неподдерживаемую версию Kotlin Gradle Plugin,
/// поэтому читаем accent-цвета напрямую через канал в MainActivity.
class WallpaperTheme {
  const WallpaperTheme._();

  static const MethodChannel _channel = MethodChannel('nefitness/theme');

  static Color? _cache;

  /// Возвращает seed-цвет из системной палитры или null, если Android < 12.
  static Future<Color?> accentColor() async {
    if (_cache != null) return _cache;
    try {
      final colors = await _channel.invokeMethod<List<Object?>>(
        'wallpaperColors',
      );
      if (colors == null || colors.isEmpty) return null;
      final value = colors.first;
      if (value is! int) return null;
      _cache = Color(value);
      return _cache;
    } catch (_) {
      return null;
    }
  }
}
