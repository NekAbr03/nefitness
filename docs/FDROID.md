# F-Droid: статус

Приложение теперь собрано как FOSS-вариант: без Google Play Services и ML Kit.

## Что уже сделано

- **Google Drive через SAF**: пользователь выбирает папку системным
  файловым пикером (Google Drive, Downloads, SD-карта, Nextcloud).
  Приложение получает доступ только к этой папке, без
  `MANAGE_EXTERNAL_STORAGE` и без OAuth.
- **Штрихкод через ZXing** (`flutter_zxing`, FOSS) вместо ML Kit.
- WebDAV, локальные бэкапы и шифрование остались.
- Нет рекламы, аналитики и трекинга.

## Осталось для F-Droid

1. **Лицензия.** В проекте нет `LICENSE`. Нужно выбрать GPL-3.0,
   Apache-2.0 или MIT.
2. **Публичный репозиторий.** Нужен GitHub/GitLab с тегом версии.
3. **Воспроизводимая сборка.** F-Droid собирает APK из исходников и
   сравнивает. Для Flutter нужно проверить, что сборка не зависит от
   путей/времени; иногда требуется фиксированный Flutter SDK.
4. **Метаданные F-Droid** (`metadata/com.nekabr.recomp.yml`): категория,
   лицензия, исходники, issue tracker, anti-features.
5. **Иконка, описание, скриншоты** — можно через
   `fastlane/metadata/android/ru/full_description.txt` и т.д.
6. **Подпись** — F-Droid подписывает своим ключом; debug-подпись не
   подходит для публикации.

## Практический план

1. Выбрать лицензию и добавить `LICENSE`.
2. Создать публичный репозиторий и тег версии.
3. Добавить metadata и fastlane-описание.
4. Собрать релиз, проверить отсутствие `com.google.android.gms` и
   `com.google.mlkit` в APK.
5. Отправить merge request в F-Droid.

## Проверка зависимостей

```powershell
# после сборки APK
Select-String -Path build\app\outputs\flutter-apk\app-release.apk `
  -Pattern "com.google.android.gms|com.google.mlkit"
```

Если строки не находятся — Google-зависимостей в APK нет.
