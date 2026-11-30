<div align="center">

# neFitness

**Локальный фитнес- и нутриционный компаньон для Android.**

Дневник еды и напитков, тренировки под реальный график смен, сон и активность из Health Connect, AI-тренер, который знает твой день, и домашний виджет Material You. Без аккаунта, бэкенда и телеметрии.

[![Flutter](https://img.shields.io/badge/Flutter-3.38-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Android](https://img.shields.io/badge/Android-8%2B-3DDC84?logo=android&logoColor=white)](#требования)
[![Тесты](https://img.shields.io/badge/тесты-94%20зелёных-brightgreen)](#качество)
[![Behance](https://img.shields.io/badge/Behance-AI--тренер-1769FF?logo=behance&logoColor=white)](https://www.behance.net/gallery/259266469/neFitness-fitnes-i-pitanie-bez-oblaka)
[![Лицензия](https://img.shields.io/badge/лицензия-GPL--3.0--or--later-blue)](LICENSE)
[![Android APK](https://github.com/NekAbr03/nefitness/actions/workflows/android-apk.yml/badge.svg)](https://github.com/NekAbr03/nefitness/actions/workflows/android-apk.yml)

<img src="docs/screenshots/workouts.png" width="300" alt="Экран тренировок с выбором недели и сменой из календаря" />

</div>

## Почему neFitness?

Большинство фитнес-приложений просят аккаунт, облако и подписку. neFitness устроен наоборот:

- **Всё на устройстве** — источник правды это SQLite. Бэкенда, в который нужно входить, нет.
- **Под реальный график** — смены, выходные и тренировки являются частью модели, а не идеализированной недели Пн–Вс.
- **Свой AI** — тренер работает с любым OpenAI-совместимым провайдером, ключ лежит в Android Keystore.
- **Material You там, где это важно** — домашний виджет написан на нативном Jetpack Glance и берёт динамические цвета системы.

Это личный проект и полигон для приватного, AI-assisted Android-разработки.

## Возможности

### Питание и напитки

- Кольцо калорий, цель и коридор дефицита, BMR + активность из Health Connect, БЖУ.
- Приёмы пищи: завтрак, обед, ужин, перекус и полноценная категория **«Напитки»**.
- Добавление еды текстом, фото или штрихкодом (OpenFoodFacts). AI-парсер возвращает строгий JSON, показывает предпросмотр и даёт поправить граммы до сохранения.
- Перетаскивание записей между приёмами; напитки остаются внутри «Напитков».
- Вода и напитки считаются отдельно; библиотека продуктов и быстрое добавление ускоряют повторные записи.

### Тренировки

- Две редактируемые программы, недельное расписание, заметки и корректировки тренера.
- Выбор любой недели текущего месяца, текущая неделя закреплена, отметки выполнения по дням и итог «выполнено X из Y».
- Режим сессии с подходами, таймерами отдыха, удержаниями и логами.
- AI-планы и распределение недели.
- Бейджи рабочего дня берутся из Android-календаря: смена, выходной или ничего, если события не подошли.

### Health Connect и восстановление

- Шаги, активные калории, фазы сна (глубокий / лёгкий / REM / бодрствование) и тренировки.
- Повторный запрос разрешений, если Android молча отозвал доступ.
- Длительность сна считается по фазам, затем по сессии — а не по времени в постели.
- Вес, процент жира, мышцы, BMR и графики прогресса.

### AI-тренер

- Стриминг ответов через SSE, фото в сообщениях, tool calling и память тренера.
- Контекст из питания, тренировок, смен и сна.
- OpenAI-совместимые провайдеры (Gemini, OpenAI, локальные шлюзы и т.д.); ключ свой.
- Ключ хранится в Android Keystore через `flutter_secure_storage` и уходит только в запросах к выбранному провайдеру.

### Домашний виджет Material You

- Нативный **Jetpack Glance** — без Flutter-движка в лаунчере.
- Динамические цвета Material You: сменил обои — сменилась палитра виджета.
- Адаптивные раскладки для 4×2, 4×3 и выше; калории, шаги, вода и строка тренировки, когда есть место.
- Быстрые действия: еда, тренировка, совет; данные передаются через `home_widget`.

### Приватность и бэкапы

- Локальный SQLite; без аккаунта, аналитики и бэкенда.
- Опциональные шифрованные бэкапы (AES-256-GCM + PBKDF2) в файл или WebDAV.
- Данные Health Connect остаются на устройстве.
- Это не медицинское изделие и не медицинская рекомендация.

## Скриншоты

| AI-тренер | Виджет Material You |
|:--:|:--:|
| <img src="docs/screenshots/coach.png" width="260" alt="Чат с AI-тренером" /> | <img src="docs/screenshots/widget.png" width="420" alt="Домашний виджет Material You" /> |

## Стек

| Слой | Выбор |
|---|---|
| UI | Flutter 3.38, Material 3, Riverpod 3 |
| Хранение | SQLite через `sqflite`, схема v16 с миграциями |
| Здоровье | `health` 13.3.2 — Health Connect: шаги, калории, сон, тренировки |
| AI | OpenAI-совместимые HTTP API, SSE-стриминг, BYOK, Android Keystore |
| Виджет | Jetpack Glance 1.2, `home_widget` 0.10, динамические цвета Material You |
| Графики | `fl_chart` |
| Камера и зрение | `image_picker`, `flutter_image_compress`, `flutter_zxing` |
| CI | GitHub Actions: analyze, тесты, APK-артефакт |

## Архитектура

```mermaid
flowchart LR
  subgraph Телефон
    UI[Flutter UI<br/>Material 3] --> State[Riverpod]
    State --> DB[(SQLite)]
    State --> HC[Health Connect]
    State --> Key[Android Keystore]
    State --> Prefs[HomeWidget prefs]
    Prefs --> Widget[Glance widget<br/>Material You]
    DB --> Widget
    Calendar[Android Calendar] --> State
  end
  State --> AI[OpenAI-совместимый API<br/>ключ пользователя]
```

UI не общается с нашим сервером. Сеть используется только для выбранного AI-провайдера, календаря через Android API, OpenFoodFacts и опциональных бэкапов.

## Запуск

### Требования

- Flutter 3.38.7 / Dart 3.10.7
- Android 8.0 (API 26) или новее
- Health Connect на Android 14+ — опционально

```bash
git clone https://github.com/NekAbr03/nefitness.git
cd nefitness
flutter pub get
flutter run
```

### Сборка и тесты

```bash
flutter analyze
flutter test
flutter build apk --release
```

APK появится в `build/app/outputs/flutter-apk/app-release.apk`. GitHub Actions прогоняет те же проверки и загружает APK-артефакт.

### Настройка AI

Открой **Настройки → AI-провайдер**, выбери OpenAI-совместимый пресет (или свой Base URL), укажи модель и API-ключ, сохрани. Ключ остаётся в Android Keystore; запросы идут напрямую с телефона к провайдеру.

### Health Connect

Установи Health Connect, открой карточку здоровья и выдай доступ на чтение. Если Android сбросил разрешение — на карточке есть кнопка **«Переспросить»**.

## Качество

- `flutter analyze` — чисто.
- **94 теста** покрывают базу, миграции, статистику сна, парсинг еды, drag-and-drop в дневнике, определение рабочего дня и шифрование бэкапов.
- GitHub Actions собирает release APK на каждый push в `main`.

## Структура проекта

```
lib/
  core/        ключи дней, статистика сна, определение рабочего дня
  data/        схема SQLite и DAO, модели, сервисы (AI, здоровье, календарь, бэкапы)
  providers/   состояние на Riverpod
  ui/          дашборд, еда, тренировки, тренер, прогресс, настройки
android/       Kotlin-мосты и домашний виджет на Jetpack Glance
test/          unit- и widget-тесты
docs/          скриншоты и заметки по доставке
```

## Планы

- Релиз в F-Droid.
- Экран готовки: рецепты из того, что есть дома, под остаток КБЖУ и с учётом смен.
- Превью и больше размеров виджета.
- Больше инсайтов по сну и восстановлению.

## Лицензия

GPL-3.0-or-later. Подробнее — [LICENSE](LICENSE).
