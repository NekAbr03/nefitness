/// Имена таблиц в одном месте, чтобы DAO и миграции не расходились.
class Tables {
  const Tables._();

  static const String userProfile = 'user_profile';
  static const String measurements = 'measurements';
  static const String foodProducts = 'food_products';
  static const String foodEntries = 'food_entries';
  static const String healthDays = 'health_days';
  static const String workoutSessions = 'workout_sessions';
  static const String exerciseLogs = 'exercise_logs';
  static const String appSettings = 'app_settings';
  static const String workSchedule = 'work_schedule';
  static const String chatMessages = 'chat_messages';
  static const String exercises = 'exercise_catalog';
  static const String workoutPlanItems = 'workout_plan_items';
  static const String workoutCalendar = 'workout_calendar';
  static const String workoutPrograms = 'workout_programs';
  static const String workoutDayOverrides = 'workout_day_overrides';
  static const String coachNotes = 'coach_notes';
  static const String coachMemory = 'coach_memory';
  static const String calendarEvents = 'calendar_events';
}
