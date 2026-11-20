# neFitness — компактный handoff

## Проект

- `C:\nekabr Fitness`, Flutter 3.38.7 / Dart 3.10.7, Android API 26+.
- Пакет `ne_fitness`, applicationId `com.nekabr.recomp`, имя **neFitness**.
- Local-First: SQLite на устройстве, байк-ключ в `flutter_secure_storage`,
  своего бэкенда нет. AI — OpenAI-совместимые API напрямую с телефона.
- Git `main`, remote нет. Сборка: `flutter build apk --release`
  (подпись debug, пока нет `android/key.properties`).
- Тесты: **66**, `flutter analyze` чисто.

## Что готово

**Питание**
- Дашборд: кольцо калорий, расход = BMR + активные ккал HC, коридор дефицита,
  БЖУ-бары, карточка сна/шагов, дневник по приёмам, быстрое добавление.
- Переключение дней стрелками, у каждого дня свои записи; вес меняется в любой
  момент через чип «Вес … · изменить».
- Ввод еды: текст/фото (сжатие), штрихкод → OpenFoodFacts, AI-парсер в строгий
  JSON, предпросмотр с правкой граммов, автодобавление в библиотеку продуктов.
- Кнопка демо-дней удалена: тестовые дни уже добавлены, сервис и UI убраны.

**Health Connect**
- Шаги, активные ккал, сон (`SLEEP_SESSION` + `SLEEP_ASLEEP` + in-bed, union,
  «сон, закончившийся в этот день»), тренировки (`WORKOUT`, READ_EXERCISE).
- Новые разрешения требуют повторной выдачи в HC.

**Замеры и прогресс**
- Замеры вручную и со скриншота Xiaomi Home (vision).
- Вкладка «Прогресс»: график веса, дельта, жир/мышцы/BMR, история с удалением.

**Тренировки**
- Две именованные программы («Верх и кор», «Тяга и низ»), недельное расписание
  Пн–Вс → программа/отдых, переименование программ.
- Список с инструкциями, компактная строка разминки, маркеры «перерыв N с»,
  редактирование упражнений/подходов/отдыха, ИИ-план (начинается с warmup) и
  ИИ-распределение недели.
- Сессия: подходы, секундомер удержаний, таймер отдыха, запись логов.
- Ручная отметка «выполнено/не выполнено» на сегодня.
- Корректировка только сегодняшней тренировки (`workout_day_overrides`) и
  заметка тренера к дню.

**Тренер (чат)**
- История в SQLite, Markdown, фото (vision), быстрые промпты, очистка.
- Tool calling (12 инструментов): профиль, замеры, питание, HC, тренировки,
  недельный план, график смен, календарь, поиск продуктов + память
  (`remember_fact`, `forget_fact`, `get_memory`). При отказе провайдера —
  fallback на расширенный контекст.
- Действия с подтверждением: `set_weight`, `update_week`, `update_program`,
  `update_today`, `set_workout_note`, `update_profile` (дефицит, белок,
  активность, рост, год рождения, рабочее окно, формат смен/5-2),
  `save_memory` (запасной путь, если tools недоступны),
  `add_calendar_event` (событие/напоминание в Android-календаре).
- **Память тренера**: таблица `coach_memory`, уникальный `key` — повторное
  сохранение перезаписывает факт, а не копит дубли. Лимит 80 фактов × 2000
  символов, дайджест в промпте ≤ 3200 символов. Экран «Память тренера»:
  добавление, правка, удаление одного факта, очистка всей памяти, счётчик и
  объём текста. Вход — из чата (иконка с бейджем) и Настроек.
- **Дневной сброс контекста**: в запрос уходят только сообщения с 00:00
  текущего дня (последние 12) + дайджест памяти. Вчерашняя история остаётся
  видимой локально, но провайдеру не отправляется. В чате есть баннер-
  объяснение.

**Календарь и напоминания**
- Android Calendar Provider через MethodChannel `nefitness/calendar`
  (`CalendarBridge.kt`): список календарей, чтение событий, создание события
  с reminder, удаление. Без Google OAuth.
- Кэш `calendar_events` в SQLite, окно −7…+45 дней, синхронизация не чаще
  раза в 5 минут. Контекст тренера видит события на 7 дней вперёд.
- Настройки: Настройки → Календарь — подключение, выбор календаря для записи,
  обновление, напоминания за 15/30/60/120/180 минут.
- Кнопка «Добавить в календарь» на сегодняшней тренировке: дата, время,
  длительность, событие + локальное уведомление.
- `flutter_local_notifications` + `timezone`; канал «Тренировки», inexact
  alarms (без разрешения на точные будильники), восстановление после
  перезагрузки.
- Разрешения: `READ_CALENDAR`, `WRITE_CALENDAR`, `POST_NOTIFICATIONS`,
  `RECEIVE_BOOT_COMPLETED`; desugaring в `build.gradle.kts`.

**Облачный бэкап**
- WebDAV (Яндекс.Диск, Nextcloud, Synology, ownCloud): реквизиты в
  Android Keystore, PROPFIND-список, PUT/GET/DELETE, автосоздание папки
  (MKCOL), хранение последних N файлов.
- JSON можно шифровать паролем: AES-256-GCM + PBKDF2-SHA256 (120k итераций),
  формат `.nefbackup`; пароль в Keystore, в файл не попадает.
- Автобэкап раз в день при запуске, настройки провайдера/авто/retention.
- Восстановление из списка файлов с подтверждением и инвалидацией экранов.
- **Google Drive больше не через OAuth.** Бэкапы пишутся в папку, выбранную
  системным SAF-picker: Google Drive, Downloads, SD-карта, Nextcloud.
  Приложение видит только выбранную папку, доступ ко всем файлам не нужен.
  Это убирает Play Services, старый экран авторизации и подходит для F-Droid.
- Android-клиент Google Cloud и OAuth-проект `neFitness` больше не используются;
  их можно удалить.
- JSON-экспорт остаётся переносимым: его можно отправить тренеру/ИИ для
  обсуждения; для восстановления — облачный бэкап.
- SHA-1 debug-ключа (текущая подпись release):
  `3A:B9:42:BA:9C:70:9D:F5:56:1C:59:16:71:C3:DD:C3:CF:7B:41:98`.

**Настройки**
- 18 провайдеров с официальными Base URL (Google Gemini, OpenAI, DeepSeek,
  Mistral, xAI, Together, Fireworks, Perplexity, Cohere, Cerebras, SambaNova,
  DashScope, Zhipu, SiliconFlow, GitHub Models, OpenRouter, Groq, Custom).
- Выбор поиском, автоопределение по ключу (`AIza…` → Google и т.д.) и хосту.
- Модели: тексты/фото, живой `/models`, проверка vision (1×1 PNG), проверка
  связи; префикс `models/` у Google автоматически срезается.
- Цели, рабочее окно (10–22 по умолчанию), тема (Material You из обоев).
- Экспорт/импорт JSON всей базы (ключ не входит), после импорта справочники
  досеваются.

**UI**
- Material 3 Expressive + Material You: теперь читается **полная системная
  палитра** accent/neutral (52 тона), а не один seed. `ColorScheme` собирается
  из реальных тонов Android, поэтому цвета совпадают с другими приложениями.
- Плавающая нижняя панель: «таблетка» 58 dp с четырьмя разделами
  (Сегодня · Тренировки · Прогресс · Настройки) + отдельный круг тренера 58 dp.
  Чистый MD3: непрозрачный `surfaceContainer`, активный пункт —
  `secondaryContainer`, без blur, стекла и теней. Активная вкладка
  разворачивается в пилюлю с подписью.
- Макеты и токены: `design/home-screen-light.svg`, `design/nav-preview.html`,
  `design/tokens.json`, `design/README.md`. Figma-файл:
  `https://www.figma.com/design/QFut5RWY1BJyb5BDVQZk4D/neFitness`.
- Календарь: если он подключён, смены берутся из событий; ручной импорт
  отключается (выбор «Из календаря / Вручную»).

## База (schema v12)

`user_profile`, `measurements`, `food_products`, `food_entries`, `health_days`
(+workout_count/minutes), `workout_sessions`, `exercise_logs`, `app_settings`
(+work hours/pattern, calendar settings, backup settings), `work_schedule`,
`chat_messages` (+actions_json/applied), `exercise_catalog`,
`workout_plan_items`, `workout_calendar`, `workout_programs`,
`workout_day_overrides`, `coach_notes`, `coach_memory`, `calendar_events`.
`coach_memory`: `id`, `key UNIQUE`, `category`, `value`, `source`,
`created_at`, `updated_at`; индекс по `updated_at`.
`calendar_events`: `event_id`, `calendar_id`, `calendar_name`, `title`,
`start_at`, `end_at`, `all_day`, `location`, `description`, `availability`,
`synced_at`; индекс по `start_at`.
Настройки бэкапа: `backup_provider`, `backup_auto`, `backup_last_at`,
`backup_keep`. Источник смен: `use_calendar_shifts` (v12).

Важно:
- Android `execSQL` выполняет один statement за вызов — все сиды разбиты.
- При открытии БД работает самовосстановление справочников (упражнения, план,
  календарь, программы) с логом `neFitness DB: …`.

## Инфраструктура

- APK: `flutter build apk --release` → **69.8 МБ** (без ML Kit/Play
  Services). Для телефона: `.\scripts\serve-apk.ps1` (HTTP по Wi-Fi /
  Tailscale), Taildrop, ADB или GitHub Actions
  (`.github/workflows/android-apk.yml`). Подробно — `docs/APK_DELIVERY.md`.
- Entire: CLI 0.13.4, плагин `.opencode/plugin/entire.ts` (локальный патч
  `cmd.exe` вместо `sh` для Windows). Сессия трекается, трейлер
  `Entire-Checkpoint` в коммиты добавляется, но чекпоинт не собирается:
  `live transcript is empty or unreadable` (CLI OpenCode 1.18.23 не видит
  сессию Desktop). История до плагина не импортирована.
- Глобальный `~/.config/opencode/opencode.json` исправлен (лишний
  `mcp.servers`), бэкап `.bak`.

## Дальше (согласовано)

1. **Релиз в F-Droid** — код и лицензия готовы: SAF-папка вместо Google
   Drive, ZXing вместо ML Kit, GPL-3.0-or-later, fastlane и черновик
   метаданных. APK без `com.google.android.gms`/`com.google.mlkit`.
   Осталось создать публичный репозиторий с тегом `v1.0.0`, добавить
   скриншоты и отправить MR в fdroiddata. План: `docs/FDROID.md`.
2. **Сон за сегодня**: 4:21 в приложении против 3:27 в GadgetBridge /
   Google Fit / Sleep as Android.
3. Виджеты, поточный ввод, доступ к еде, напитки.
4. Память тренера — нужен конкретный баг-сценарий.
5. Больше двух программ и графики КБЖУ.
