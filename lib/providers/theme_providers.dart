import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/wallpaper_theme.dart';

/// Seed-цвет из обоев (Material You). null — система не отдала палитру.
final wallpaperSeedProvider = FutureProvider<Color?>((ref) {
  return WallpaperTheme.accentColor();
});
