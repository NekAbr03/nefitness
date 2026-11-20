import 'dart:async';

import 'package:flutter/services.dart';

/// Принимает действия ярлыков приложения и кнопок виджета из Android.
class ShortcutService {
  ShortcutService() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shortcut' && call.arguments is String) {
        final action = (call.arguments as String).trim();
        if (action.isNotEmpty) _controller.add(action);
      }
    });
  }

  static const MethodChannel _channel = MethodChannel('nefitness/shortcuts');
  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  Stream<String> get actions => _controller.stream;

  /// Сообщает Android, что Dart готов, и забирает действие холодного старта.
  Future<void> init() async {
    try {
      await _channel.invokeMethod<void>('ready');
      final pending = await _channel.invokeMethod<String>('consume');
      if (pending != null && pending.isNotEmpty) {
        _controller.add(pending);
      }
    } catch (_) {
      // Не Android или канал недоступен — ярлыки просто не работают.
    }
  }

  Future<void> dispose() => _controller.close();
}
