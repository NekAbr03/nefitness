import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Активная вкладка нижней навигации: 0 — «Сегодня», 1 — «Тренер», 2 — настройки.
final selectedTabProvider = NotifierProvider<SelectedTabController, int>(
  SelectedTabController.new,
);

class SelectedTabController extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}
