import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 0 — «Сегодня», 1 — «Тренировки», 2 — «Прогресс», 3 — «Тренер»,
/// 4 — настройки.
final selectedTabProvider = NotifierProvider<SelectedTabController, int>(
  SelectedTabController.new,
);

class SelectedTabController extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}
