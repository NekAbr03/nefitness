import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/coach_memory.dart';
import 'app_providers.dart';

/// Все факты, которые тренер помнит о пользователе.
final coachMemoryProvider = FutureProvider<List<CoachMemory>>((ref) {
  return ref.watch(appDatabaseProvider).memories.all();
});

/// Запись/удаление памяти. После изменения обновляем и список, и статистику БД.
final coachMemoryActionsProvider = Provider<CoachMemoryActions>(
  CoachMemoryActions.new,
);

class CoachMemoryActions {
  CoachMemoryActions(this._ref);

  final Ref _ref;

  Future<CoachMemory> save({
    required String key,
    required CoachMemoryCategory category,
    required String value,
    String source = 'user',
  }) async {
    final memory = await _ref
        .read(appDatabaseProvider)
        .memories
        .save(key: key, category: category.code, value: value, source: source);
    _refresh();
    return memory;
  }

  Future<CoachMemory> update(
    CoachMemory memory, {
    String? key,
    CoachMemoryCategory? category,
    String? value,
  }) async {
    final updated = await _ref
        .read(appDatabaseProvider)
        .memories
        .updateEntry(memory, key: key, category: category?.code, value: value);
    _refresh();
    return updated;
  }

  Future<void> delete(CoachMemory memory) async {
    final id = memory.id;
    if (id != null) {
      await _ref.read(appDatabaseProvider).memories.deleteById(id);
    } else {
      await _ref.read(appDatabaseProvider).memories.deleteByKey(memory.key);
    }
    _refresh();
  }

  Future<void> clear() async {
    await _ref.read(appDatabaseProvider).memories.clear();
    _refresh();
  }

  void _refresh() {
    _ref.invalidate(coachMemoryProvider);
    _ref.invalidate(databaseStatsProvider);
  }
}
