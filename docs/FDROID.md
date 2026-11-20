# F-Droid: что нужно для релиза

Коротко: приложение **реально** довести до F-Droid, но в текущем виде есть
два блокера — проприетарные зависимости Google.

## Блокеры

1. **Google Drive OAuth** — `google_sign_in` тянет
   `com.google.android.gms:play-services-auth`. Это проприетарная
   библиотека Google Play Services. Для основного репозитория F-Droid это
   проблема (NonFreeDep).
2. **Сканер штрихкодов** — `mobile_scanner` на Android использует
   **ML Kit** (проприетарный). Тоже NonFreeDep.

Всё остальное выглядит совместимым:

- `health` использует `androidx.health.connect` (AndroidX, Apache 2.0),
  не Play Services;
- `flutter_secure_storage` — Android Keystore;
- `sqflite` — SQLite в приватной папке;
- `image_picker`, `file_picker`, `share_plus` — системные intents/SAF;
- AI-провайдеры — обычный HTTPS + BYOK, без трекинга;
- рекламы и аналитики нет;
- нет доступа ко всем файлам (`MANAGE_EXTERNAL_STORAGE` не нужен).

## Два варианта

### Вариант A — FOSS-сборка (рекомендую для F-Droid)

- Google Drive через **SAF**: пользователь один раз выбирает папку в
  системном файловом пикере, приложение пишет туда бэкапы. Без OAuth,
  Play Services и старого экрана Google.
- Штрихкод — `flutter_zxing` (ZXing, Apache 2.0) вместо ML Kit. Либо
  отключить сканер в FOSS-сборке.
- WebDAV и локальные бэкапы остаются.
- Одна сборка, без Google-зависимостей, проходит F-Droid.

### Вариант B — два flavor

- `foss`: WebDAV + SAF, ZXing, без Google.
- `full`: Google Drive OAuth + ML Kit, распространяется через GitHub
  Releases, не через F-Droid.

Больше кода, зато Google Drive через API остаётся.

## Что ещё нужно для F-Droid

1. **Лицензия.** Сейчас в проекте нет `LICENSE`. Нужно выбрать:
   GPL-3.0, Apache-2.0 или MIT. F-Droid принимает любую FOSS-лицензию.
2. **Публичный репозиторий.** Сейчас remote нет. Нужен GitHub/GitLab с
   тегом версии.
3. **Воспроизводимая сборка.** F-Droid собирает APK из исходников и
   сравнивает. Для Flutter это возможно, но нужно проверить, что сборка
   не зависит от путей/времени; иногда требуется `--build-number` и
   фиксированный Flutter SDK.
4. **Метаданные F-Droid** (`metadata/com.nekabr.recomp.yml`): категория,
   лицензия, исходники, issue tracker, anti-features.
5. **Иконка, описание, скриншоты** — можно через
   `fastlane/metadata/android/ru/full_description.txt` и т.д.
6. **Подпись** — F-Droid подписывает своим ключом; debug-подпись не
   подходит для публикации.

## Практический план

1. Добавить локальные бэкапы через SAF (уже добавлено сохранение JSON в
   память через системный picker).
2. Перевести Google Drive на SAF-папку (убирает Play Services и старый
   экран авторизации).
3. Заменить `mobile_scanner` на `flutter_zxing` или сделать сканер
   опциональным.
4. Добавить `LICENSE`, публичный репозиторий и metadata.
5. Собрать `foss`-вариант без Google-зависимостей и проверить
   `apkanalyzer`/`grep` на отсутствие `com.google.android.gms`.
6. Отправить merge request в F-Droid.

Пока не выбран вариант A/B и лицензия, менять зависимости нет смысла.
