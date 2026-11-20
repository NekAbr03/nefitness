import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wallpaper_theme.dart';

/// Полная системная палитра Material You. null — Android < 12.
final wallpaperPaletteProvider = FutureProvider<WallpaperPalette?>((ref) {
  return WallpaperTheme.palette();
});
