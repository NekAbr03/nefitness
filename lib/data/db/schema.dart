import 'package:sqflite/sqflite.dart';

import 'drink_kinds.dart';
import 'tables.dart';

/// DDL версии схемы 1.
///
/// Особенности:
/// * все даты — `INTEGER` (millisecondsSinceEpoch), все bool — `INTEGER 0/1`;
/// * `day` — локальный ключ `yyyy-MM-dd`, по нему строятся все агрегаты;
/// * `food_entries` хранит «снимок» КБЖУ, `food_products` — ценность на 100 г;
/// * штрихкод уникален, но может отсутствовать (partial unique index).
const List<String> kSchemaV1 = <String>[
  '''
  CREATE TABLE ${Tables.userProfile} (
    id INTEGER PRIMARY KEY,
    sex TEXT NOT NULL,
    birth_year INTEGER,
    height_cm REAL,
    activity_factor REAL NOT NULL,
    target_deficit_kcal INTEGER NOT NULL,
    protein_g_per_kg REAL NOT NULL,
    manual_bmr_kcal REAL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    CHECK (id = 1)
  )
  ''',
  '''
  CREATE TABLE ${Tables.measurements} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    day TEXT NOT NULL,
    measured_at INTEGER NOT NULL,
    weight_kg REAL NOT NULL,
    body_fat_pct REAL,
    muscle_mass_kg REAL,
    bmr_kcal REAL,
    source TEXT NOT NULL,
    note TEXT,
    created_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_measurements_measured_at
    ON ${Tables.measurements} (measured_at DESC)
  ''',
  '''
  CREATE TABLE ${Tables.foodProducts} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    barcode TEXT,
    name TEXT NOT NULL,
    brand TEXT,
    kcal_per_100g REAL NOT NULL,
    protein_per_100g REAL NOT NULL DEFAULT 0,
    fat_per_100g REAL NOT NULL DEFAULT 0,
    carbs_per_100g REAL NOT NULL DEFAULT 0,
    fiber_per_100g REAL NOT NULL DEFAULT 0,
    default_grams REAL NOT NULL DEFAULT 100,
    is_favorite INTEGER NOT NULL DEFAULT 0,
    use_count INTEGER NOT NULL DEFAULT 0,
    last_used_at INTEGER,
    source TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE UNIQUE INDEX idx_food_products_barcode
    ON ${Tables.foodProducts} (barcode)
    WHERE barcode IS NOT NULL
  ''',
  '''
  CREATE INDEX idx_food_products_name
    ON ${Tables.foodProducts} (name COLLATE NOCASE)
  ''',
  '''
  CREATE TABLE ${Tables.foodEntries} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    day TEXT NOT NULL,
    consumed_at INTEGER NOT NULL,
    meal_type TEXT NOT NULL,
    name TEXT NOT NULL,
    brand TEXT,
    barcode TEXT,
    grams REAL NOT NULL,
    kcal REAL NOT NULL,
    protein_g REAL NOT NULL DEFAULT 0,
    fat_g REAL NOT NULL DEFAULT 0,
    carbs_g REAL NOT NULL DEFAULT 0,
    fiber_g REAL NOT NULL DEFAULT 0,
    source TEXT NOT NULL,
    product_id INTEGER REFERENCES ${Tables.foodProducts} (id) ON DELETE SET NULL,
    photo_path TEXT,
    created_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_food_entries_day
    ON ${Tables.foodEntries} (day, consumed_at)
  ''',
  '''
  CREATE INDEX idx_food_entries_product
    ON ${Tables.foodEntries} (product_id)
  ''',
  '''
  CREATE TABLE ${Tables.healthDays} (
    day TEXT PRIMARY KEY,
    steps INTEGER NOT NULL DEFAULT 0,
    active_kcal REAL NOT NULL DEFAULT 0,
    sleep_minutes INTEGER,
    sleep_start INTEGER,
    sleep_end INTEGER,
    synced_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE ${Tables.workoutSessions} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    day TEXT NOT NULL,
    program_day INTEGER NOT NULL,
    started_at INTEGER NOT NULL,
    finished_at INTEGER,
    note TEXT,
    CHECK (program_day IN (1, 2))
  )
  ''',
  '''
  CREATE UNIQUE INDEX idx_workout_sessions_day
    ON ${Tables.workoutSessions} (day, program_day)
  ''',
  '''
  CREATE TABLE ${Tables.exerciseLogs} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id INTEGER NOT NULL
      REFERENCES ${Tables.workoutSessions} (id) ON DELETE CASCADE,
    exercise_key TEXT NOT NULL,
    set_index INTEGER NOT NULL,
    target_reps INTEGER,
    reps INTEGER,
    hold_seconds INTEGER,
    weight_kg REAL,
    completed INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_exercise_logs_session
    ON ${Tables.exerciseLogs} (session_id, exercise_key, set_index)
  ''',
  '''
  CREATE TABLE ${Tables.appSettings} (
    id INTEGER PRIMARY KEY,
    provider_preset TEXT NOT NULL,
    base_url TEXT NOT NULL,
    text_model_id TEXT NOT NULL,
    vision_model_id TEXT NOT NULL,
    theme_preference TEXT NOT NULL,
    onboarding_done INTEGER NOT NULL DEFAULT 0,
    last_health_sync_at INTEGER,
    updated_at INTEGER NOT NULL,
    CHECK (id = 1)
  )
  ''',
];

/// Создаёт схему версии 1 одной транзакцией batch.
Future<void> createSchemaV1(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV1) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// DDL версии 2: график смен и история чата с тренером.
const List<String> kSchemaV2 = <String>[
  '''
  CREATE TABLE ${Tables.workSchedule} (
    date TEXT PRIMARY KEY,
    day_type TEXT NOT NULL,
    note TEXT,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_work_schedule_type
    ON ${Tables.workSchedule} (day_type)
  ''',
  '''
  CREATE TABLE ${Tables.chatMessages} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    role TEXT NOT NULL,
    content TEXT NOT NULL,
    created_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_chat_messages_created_at
    ON ${Tables.chatMessages} (created_at)
  ''',
];

/// Миграция `1 → 2`.
Future<void> upgradeToV2(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV2) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// DDL версии 3: библиотека упражнений и редактируемая программа по дням.
const List<String> kSchemaV3 = <String>[
  '''
  CREATE TABLE ${Tables.exercises} (
    key TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT NOT NULL,
    kind TEXT NOT NULL,
    sets INTEGER NOT NULL DEFAULT 3,
    target_reps INTEGER,
    target_seconds INTEGER,
    rest_seconds INTEGER NOT NULL DEFAULT 90,
    muscle_group TEXT,
    equipment TEXT,
    is_custom INTEGER NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE ${Tables.workoutPlanItems} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    program_day INTEGER NOT NULL,
    exercise_key TEXT NOT NULL
      REFERENCES ${Tables.exercises} (key) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    sets INTEGER NOT NULL,
    target_reps INTEGER,
    target_seconds INTEGER,
    rest_seconds INTEGER NOT NULL,
    note TEXT,
    CHECK (program_day IN (1, 2)),
    UNIQUE (program_day, position)
  )
  ''',
  '''
  CREATE INDEX idx_workout_plan_day
    ON ${Tables.workoutPlanItems} (program_day, position)
  ''',
];

/// Базовая программа: упражнения из ТЗ и инструкции по технике.
Future<void> seedWorkoutDefaults(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in _workoutSeed) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// Миграция `2 → 3`.
Future<void> upgradeToV3(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV3) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
  await seedWorkoutDefaults(db);
}

const List<String> _workoutSeed = <String>[
  // Android execSQL выполняет только ОДИН statement на вызов, поэтому
  // упражнения и пункты плана — отдельные элементы списка.
  '''
  INSERT OR IGNORE INTO ${Tables.exercises}
    (key, name, description, kind, sets, target_reps, target_seconds,
     rest_seconds, muscle_group, equipment, is_custom, updated_at)
  VALUES
    ('wall_handstand', 'Стойка на руках у стены',
     'Ладони на полу в 15–20 см от стены, пятки упираются в стену. Тело вытянуто, рёбра вниз, дышите ровно. Держите 30–45 секунд и аккуратно сходите. Перед подходом разомните запястья 2–3 минуты.',
     'hold', 3, NULL, 40, 90, 'Плечи', 'Стена', 0,
     CAST(strftime('%s','now') AS INTEGER) * 1000),
    ('pullups', 'Подтягивания',
     'Хват чуть шире плеч, лопатки сведены. Тянитесь до подбородка выше перекладины без раскачки, опускайтесь медленно 2–3 секунды. Если 8 повторов не выходит — делайте негативы или используйте резинку.',
     'reps', 3, 8, NULL, 120, 'Спина', 'Турник', 0,
     CAST(strftime('%s','now') AS INTEGER) * 1000),
    ('pushups', 'Отжимания',
     'Ладони под плечами, корпус одной линией, локти под 45 градусов. Опускайтесь до касания грудью подставки. Колени на полу — облегчённый вариант, если техника плывёт.',
     'reps', 3, 12, NULL, 90, 'Грудь', 'Пол', 0,
     CAST(strftime('%s','now') AS INTEGER) * 1000),
    ('glute_bridge', 'Ягодичный мостик',
     'Лёжа на спине, стопы на ширине таза, пятки под коленями. Поднимайте таз до прямой линии и сжимайте ягодицы на 2 секунды. Без прогиба в пояснице, колено не выводим за носок — бережём колено.',
     'reps', 3, 15, NULL, 75, 'Ягодицы', 'Пол', 0,
     CAST(strftime('%s','now') AS INTEGER) * 1000),
    ('plank', 'Планка',
     'Локти под плечами, таз не провисает и не задирается, пресс и ягодицы напряжены. Дышите ровно. Остановитесь, если начинает тянуть поясницу.',
     'hold', 3, NULL, 45, 60, 'Кор', 'Пол', 0,
     CAST(strftime('%s','now') AS INTEGER) * 1000)
  ''',
  '''
  INSERT OR IGNORE INTO ${Tables.workoutPlanItems}
    (program_day, exercise_key, position, sets, target_reps, target_seconds, rest_seconds)
  VALUES
    (1, 'wall_handstand', 0, 3, NULL, 40, 90),
    (1, 'pushups', 1, 3, 12, NULL, 90),
    (1, 'glute_bridge', 2, 3, 15, NULL, 75),
    (1, 'plank', 3, 3, NULL, 45, 60),
    (2, 'pullups', 0, 3, 8, NULL, 120),
    (2, 'pushups', 1, 3, 12, NULL, 90),
    (2, 'glute_bridge', 2, 3, 15, NULL, 75),
    (2, 'plank', 3, 3, NULL, 45, 60)
  ''',
];

/// DDL версии 4: распределение тренировок по дням недели.
const List<String> kSchemaV4 = <String>[
  '''
  CREATE TABLE ${Tables.workoutCalendar} (
    weekday INTEGER PRIMARY KEY,
    program_day INTEGER,
    note TEXT,
    updated_at INTEGER NOT NULL,
    CHECK (weekday BETWEEN 1 AND 7),
    CHECK (program_day IS NULL OR program_day IN (1, 2))
  )
  ''',
];

const List<String> _calendarSeed = <String>[
  '''
  INSERT OR IGNORE INTO ${Tables.workoutCalendar}
    (weekday, program_day, updated_at)
  VALUES
    (1, 1, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (2, 2, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (3, NULL, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (4, 1, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (5, 2, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (6, NULL, CAST(strftime('%s','now') AS INTEGER) * 1000),
    (7, NULL, CAST(strftime('%s','now') AS INTEGER) * 1000)
  ''',
];

/// Пн/Чт — день 1, Вт/Пт — день 2, остальное отдых.
Future<void> seedWorkoutCalendar(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in _calendarSeed) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// Миграция `3 → 4`.
Future<void> upgradeToV4(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV4) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
  await seedWorkoutCalendar(db);
}

/// DDL версии 5: человеческие названия программ вместо «День 1/2».
const List<String> kSchemaV5 = <String>[
  '''
  CREATE TABLE ${Tables.workoutPrograms} (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    updated_at INTEGER NOT NULL,
    CHECK (id BETWEEN 1 AND 8)
  )
  ''',
  '''
  INSERT OR IGNORE INTO ${Tables.workoutPrograms} (id, name, updated_at)
  VALUES
    (1, 'Верх и кор', CAST(strftime('%s','now') AS INTEGER) * 1000),
    (2, 'Тяга и низ', CAST(strftime('%s','now') AS INTEGER) * 1000)
  ''',
];

Future<void> upgradeToV5(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV5) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

Future<void> seedWorkoutPrograms(DatabaseExecutor db) async {
  final batch = db.batch();
  batch.execute(kSchemaV5[1]);
  await batch.commit(noResult: true);
}

/// DDL версии 6: тренировки из Health Connect в дневном агрегате.
const List<String> kSchemaV6 = <String>[
  "ALTER TABLE ${Tables.healthDays} "
      "ADD COLUMN workout_count INTEGER NOT NULL DEFAULT 0",
  "ALTER TABLE ${Tables.healthDays} "
      "ADD COLUMN workout_minutes INTEGER NOT NULL DEFAULT 0",
];

Future<void> upgradeToV6(DatabaseExecutor db) async {
  for (final statement in kSchemaV6) {
    await db.execute(statement);
  }
}

/// DDL версии 7: рабочее окно, действия тренера и корректировка дня.
const List<String> kSchemaV7 = <String>[
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN work_start_hour INTEGER NOT NULL DEFAULT 10",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN work_end_hour INTEGER NOT NULL DEFAULT 22",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN work_pattern TEXT NOT NULL DEFAULT 'shift'",
  "ALTER TABLE ${Tables.chatMessages} ADD COLUMN actions_json TEXT",
  "ALTER TABLE ${Tables.chatMessages} "
      "ADD COLUMN actions_applied INTEGER NOT NULL DEFAULT 0",
  '''
  CREATE TABLE ${Tables.workoutDayOverrides} (
    date TEXT PRIMARY KEY,
    program_id INTEGER NOT NULL,
    items_json TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
];

Future<void> upgradeToV7(DatabaseExecutor db) async {
  for (final statement in kSchemaV7) {
    await db.execute(statement);
  }
}

/// DDL версии 8: заметки тренера к конкретному дню тренировки.
const List<String> kSchemaV8 = <String>[
  '''
  CREATE TABLE ${Tables.coachNotes} (
    date TEXT PRIMARY KEY,
    text TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
];

Future<void> upgradeToV8(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV8) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// DDL версии 9: долговременная память тренера.
///
/// `key` уникален: повторное сохранение того же факта перезаписывает значение,
/// а не копит дубли. Размер памяти дополнительно ограничен в DAO.
const List<String> kSchemaV9 = <String>[
  '''
  CREATE TABLE ${Tables.coachMemory} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    key TEXT NOT NULL UNIQUE,
    category TEXT NOT NULL DEFAULT 'other',
    value TEXT NOT NULL,
    source TEXT NOT NULL DEFAULT 'coach',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_coach_memory_updated_at
    ON ${Tables.coachMemory} (updated_at DESC)
  ''',
];

Future<void> upgradeToV9(DatabaseExecutor db) async {
  final batch = db.batch();
  for (final statement in kSchemaV9) {
    batch.execute(statement);
  }
  await batch.commit(noResult: true);
}

/// DDL версии 10: кэш Android-календаря и настройки напоминаний.
const List<String> kSchemaV10 = <String>[
  '''
  CREATE TABLE ${Tables.calendarEvents} (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id TEXT NOT NULL,
    calendar_id TEXT NOT NULL,
    calendar_name TEXT,
    title TEXT NOT NULL,
    start_at INTEGER NOT NULL,
    end_at INTEGER NOT NULL,
    all_day INTEGER NOT NULL DEFAULT 0,
    location TEXT,
    description TEXT,
    availability TEXT NOT NULL DEFAULT 'busy',
    synced_at INTEGER NOT NULL
  )
  ''',
  '''
  CREATE INDEX idx_calendar_events_start
    ON ${Tables.calendarEvents} (start_at ASC)
  ''',
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN calendar_enabled INTEGER NOT NULL DEFAULT 0",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN calendar_id TEXT",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN calendar_name TEXT",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN calendar_last_sync_at INTEGER",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN training_reminders_enabled INTEGER NOT NULL DEFAULT 1",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN training_reminder_minutes INTEGER NOT NULL DEFAULT 60",
];

Future<void> upgradeToV10(DatabaseExecutor db) async {
  for (final statement in kSchemaV10) {
    await db.execute(statement);
  }
}

/// DDL версии 11: облачные бэкапы (WebDAV/Google Drive).
const List<String> kSchemaV11 = <String>[
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN backup_provider TEXT NOT NULL DEFAULT 'none'",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN backup_auto INTEGER NOT NULL DEFAULT 0",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN backup_last_at INTEGER",
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN backup_keep INTEGER NOT NULL DEFAULT 7",
];

Future<void> upgradeToV11(DatabaseExecutor db) async {
  for (final statement in kSchemaV11) {
    await db.execute(statement);
  }
}

/// DDL версии 12: выбор источника графика смен — календарь или ручной импорт.
const List<String> kSchemaV12 = <String>[
  "ALTER TABLE ${Tables.appSettings} "
      "ADD COLUMN use_calendar_shifts INTEGER NOT NULL DEFAULT 1",
];

Future<void> upgradeToV12(DatabaseExecutor db) async {
  for (final statement in kSchemaV12) {
    await db.execute(statement);
  }
}

/// DDL версии 13: напитки. Хранятся в дневнике (`food_entries`), чтобы
/// калории и объём сразу попадали в агрегаты; `drink_kind` отличает их от еды.
const List<String> kSchemaV13 = <String>[
  "ALTER TABLE ${Tables.foodEntries} ADD COLUMN drink_kind TEXT",
  '''
  CREATE INDEX idx_food_entries_drink
    ON ${Tables.foodEntries} (day, drink_kind)
    WHERE drink_kind IS NOT NULL
  ''',
];

Future<void> upgradeToV13(DatabaseExecutor db) async {
  for (final statement in kSchemaV13) {
    await db.execute(statement);
  }
}

/// DDL версии 14: путь к фото, прикреплённому к сообщению чата.
const List<String> kSchemaV14 = <String>[
  "ALTER TABLE ${Tables.chatMessages} ADD COLUMN image_path TEXT",
];

Future<void> upgradeToV14(DatabaseExecutor db) async {
  for (final statement in kSchemaV14) {
    await db.execute(statement);
  }
}

/// DDL версии 15: вид напитка в библиотеке продуктов, чтобы кола/сок,
/// распознанные по штрихкоду или тексту, попадали в «Напитки».
const List<String> kSchemaV15 = <String>[
  "ALTER TABLE ${Tables.foodProducts} ADD COLUMN drink_kind TEXT",
];

Future<void> upgradeToV15(DatabaseExecutor db) async {
  for (final statement in kSchemaV15) {
    await db.execute(statement);
  }
}

/// DDL версии 16: без новых колонок, но старые напитки переносятся в
/// категорию «Напитки» и получают `drink_kind`.
const List<String> kSchemaV16 = <String>[];

Future<void> upgradeToV16(DatabaseExecutor db) async {
  await normalizeDrinkKinds(db);
}
