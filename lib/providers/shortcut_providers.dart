import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/services/shortcut_service.dart';

final shortcutServiceProvider = Provider<ShortcutService>((ref) {
  final service = ShortcutService();
  ref.onDispose(service.dispose);
  return service;
});
