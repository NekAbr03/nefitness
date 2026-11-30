<div align="center">

# neFitness

**A local-first fitness and nutrition companion for Android.**

Track food and drinks, plan workouts around real shifts, read sleep and activity from Health Connect, and ask an AI coach that already knows your day — without an account, a backend, or telemetry.

[![Flutter](https://img.shields.io/badge/Flutter-3.38-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Android](https://img.shields.io/badge/Android-8%2B-3DDC84?logo=android&logoColor=white)](#requirements)
[![Tests](https://img.shields.io/badge/tests-92%20passing-brightgreen)](#quality)
[![License](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE)
[![Android APK](https://github.com/NekAbr03/nefitness/actions/workflows/android-apk.yml/badge.svg)](https://github.com/NekAbr03/nefitness/actions/workflows/android-apk.yml)

<img src="docs/screenshots/workouts.png" width="300" alt="Workouts screen with week picker and calendar shift badge" />

</div>

## Why neFitness?

Most fitness apps want an account, a cloud and a subscription. neFitness is built the other way around:

- **On-device first** — SQLite is the source of truth. There is no backend to sign into.
- **Built around a real schedule** — shifts, rest days and training days are first-class, not an idealized Mon–Sun week.
- **Bring your own AI** — the coach works with any OpenAI-compatible provider; the key lives in Android Keystore.
- **Material You where it matters** — the home widget is a native Jetpack Glance widget with dynamic system colors.

The app is a personal project and a playground for privacy-first, AI-assisted Android development.

## Features

### Nutrition and drinks

- Calorie ring, target and deficit corridor, BMR + Health Connect activity, macros.
- Meals: breakfast, lunch, dinner, snack — plus a first-class **Drinks** category.
- Add food by text, photo or barcode (OpenFoodFacts). The AI parser returns strict JSON, shows a preview and lets you edit grams before saving.
- Drag entries between meals; drinks stay inside Drinks.
- Water and drinks are counted separately; a product library and quick-add keep repeat logging fast.

### Workouts

- Two editable programs, a weekly schedule, notes and coach overrides.
- A month week picker with the current week pinned, per-day completion checks and a weekly “done X of Y” summary.
- Session mode with sets, rest timers, hold timers and logs.
- AI-generated plans and weekly splits.
- Work-day badges come from the Android calendar: shift, day off, or nothing if no event matches.

### Health Connect and recovery

- Steps, active calories, sleep phases (deep / light / REM / awake) and workouts.
- A permission re-request flow, including a force re-ask when Android has silently dropped access.
- Sleep duration is calculated from phases first, then session fallbacks — not just time in bed.
- Weight, body fat, muscle, BMR and progress charts.

### AI coach

- Streaming answers over SSE, photo messages, tool calling and a persistent coach memory.
- Context from nutrition, workouts, shifts and sleep.
- OpenAI-compatible providers (Gemini, OpenAI, local gateways, etc.); bring your own key.
- The key is stored in Android Keystore via `flutter_secure_storage` and never leaves the phone except in requests to the chosen provider.

### Material You home widget

- Native **Jetpack Glance** widget — no Flutter engine in the launcher.
- Dynamic Material You colors: change the wallpaper and the widget palette follows.
- Adaptive layouts for 4×2, 4×3 and taller sizes; calories, steps, water and a workout line when there is room.
- Quick actions for food, workout and coach advice; data is pushed through `home_widget`.

### Privacy and backups

- Local SQLite; no account, no analytics, no backend.
- Optional encrypted backups (AES-256-GCM + PBKDF2) to a file or WebDAV.
- Health Connect data stays on the device.
- Not a medical device and not medical advice.

## Screenshots

| AI coach | Material You widget |
|:--:|:--:|
| <img src="docs/screenshots/coach.png" width="260" alt="AI coach chat" /> | <img src="docs/screenshots/widget.png" width="420" alt="Material You home widget" /> |

## Tech stack

| Area | Choice |
|---|---|
| UI | Flutter 3.38, Material 3, Riverpod 3 |
| Storage | SQLite via `sqflite`, schema v16 with migrations |
| Health | `health` 13.3.2 — Health Connect steps, calories, sleep, workouts |
| AI | OpenAI-compatible HTTP APIs, SSE streaming, BYOK, Android Keystore |
| Widget | Jetpack Glance 1.2, `home_widget` 0.10, Material You dynamic colors |
| Charts | `fl_chart` |
| Vision | `image_picker`, `flutter_image_compress`, `flutter_zxing` |
| CI | GitHub Actions: analyze, tests, release APK artifact |

## Architecture

```mermaid
flowchart LR
  subgraph Phone
    UI[Flutter UI<br/>Material 3] --> State[Riverpod]
    State --> DB[(SQLite)]
    State --> HC[Health Connect]
    State --> Key[Android Keystore]
    State --> Prefs[HomeWidget prefs]
    Prefs --> Widget[Glance widget<br/>Material You]
    DB --> Widget
    Calendar[Android Calendar] --> State
  end
  State --> AI[OpenAI-compatible API<br/>user's key]
```

The UI never talks to a server of ours. The only network calls are the AI provider you configure, optional calendar sync through Android APIs, optional OpenFoodFacts lookups and optional backups.

## Getting started

### Requirements

- Flutter 3.38.7 / Dart 3.10.7
- Android 8.0 (API 26) or newer
- Health Connect app on Android 14+ (optional, for health data)

```bash
git clone https://github.com/NekAbr03/nefitness.git
cd nefitness
flutter pub get
flutter run
```

### Build and test

```bash
flutter analyze
flutter test
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. The GitHub Actions workflow runs the same checks and uploads an APK artifact.

### AI setup

Open **Settings → AI provider**, choose an OpenAI-compatible preset (or a custom base URL), enter the model and API key, and save. The key is kept in Android Keystore; requests go directly from the phone to the provider.

### Health Connect

Install Health Connect, open the health card and grant read access. If Android drops the permission, use **Re-request** on the card.

## Quality

- `flutter analyze` — clean.
- **92 tests** covering the database, migrations, sleep stats, food parsing, widget drag-and-drop, work-day detection and backup encryption.
- GitHub Actions builds a release APK on every push to `main`.

## Project structure

```
lib/
  core/        day keys, sleep stats, work-day detection
  data/        SQLite schema and DAOs, models, services (AI, health, calendar, backup)
  providers/   Riverpod state
  ui/          dashboard, food, workouts, coach, progress, settings
android/       Kotlin bridges and the Jetpack Glance home widget
test/          unit and widget tests
docs/          screenshots and delivery notes
```

## Roadmap

- F-Droid release.
- Cooking screen: recipes from what is in the pantry and the remaining macros, aware of shift days.
- Widget previews and more size presets.
- More sleep and recovery insights.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

---

## По-русски

**neFitness** — локальное Android-приложение для питания, тренировок и восстановления. Дневник еды и напитков, КБЖУ, тренировки по неделям с учётом смен, сон и активность из Health Connect, AI-тренер со стримингом и фото, и домашний виджет на Jetpack Glance с динамическими цветами Material You.

Данные лежат в SQLite на телефоне, аккаунта и бэкенда нет. AI-ключ хранится в Android Keystore; запросы идут напрямую к выбранному провайдеру. Есть шифрованные бэкапы. Это личный проект, не медицинское приложение.
