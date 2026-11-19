import 'package:sqflite/sqflite.dart';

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
