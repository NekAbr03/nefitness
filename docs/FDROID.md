# F-Droid: статус и релиз

Приложение собрано как FOSS-вариант: без Google Play Services, ML Kit и OAuth.
Текущий релиз — **1.0.0 (versionCode 1)**, лицензия **GPL-3.0-or-later**.

## Что уже сделано

- **Google Drive через SAF**: пользователь выбирает папку системным
  файловым пикером (Google Drive, Downloads, SD-карта, Nextcloud).
  Приложение получает доступ только к этой папке, без
  `MANAGE_EXTERNAL_STORAGE` и без OAuth.
- **Штрихкод через ZXing** (`flutter_zxing`, FOSS) вместо ML Kit.
- WebDAV, локальные бэкапы и шифрование остались.
- Нет рекламы, аналитики и трекинга.
- `LICENSE` (GPL-3.0), уведомление об авторских правах и экран
  **Настройки → Лицензии**.
- Описания fastlane для `ru` и `en-US`.
- Черновик метаданных: `metadata/com.nekabr.recomp.yml`.
- В release-APK нет `com.google.android.gms` и `com.google.mlkit`
  (проверено распаковкой dex).

## Осталось

1. **Публичный репозиторий.** Нужен GitHub/GitLab с исходниками и тегом
   `v1.0.0`. Сейчас remote не настроен, публичного URL нет.
2. **Подставить URL** в `metadata/com.nekabr.recomp.yml` вместо `<user>`.
3. **Проверить Flutter-рецепт** из метаданных на чистой машине или через
   `fdroid build`. Если сеть/кэш pub мешают — зафиксировать зависимости
   или использовать `srclibs`.
4. **Скриншоты** для fastlane: `fastlane/metadata/android/en-US/images/
   phoneScreenshots/1.png` и т.д. (минимум 2, лучше 4–8).
5. **Отправить merge request** в
   [fdroiddata](https://gitlab.com/fdroid/fdroiddata) с файлом
   `metadata/com.nekabr.recomp.yml`.
6. **Подпись** — F-Droid подписывает сборку своим ключом. Если публикуете
   свой APK параллельно, подписи будут разными; обновление поверх
   F-Droid-версии потребует переустановки.

## Команды для публикации

```powershell
# 1. Создать пустой публичный репозиторий на GitHub/GitLab, затем:
git remote add origin https://github.com/<user>/nefitness.git
git push -u origin master
git tag -a v1.0.0 -m "neFitness 1.0.0"
git push origin v1.0.0
```

```bash
# 2. Проверить метаданные локально (нужен fdroidserver)
fdroid lint com.nekabr.recomp
fdroid build com.nekabr.recomp:1
```

```powershell
# 3. Проверить APK на проприетарные Google-зависимости
$tmp = "$env:TEMP\nefitness-apk-check"
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "$tmp.zip"
Expand-Archive "$tmp.zip" "$tmp"
Get-ChildItem "$tmp" -Filter *.dex | ForEach-Object {
  findstr /M /C:"com/google/android/gms" $_.FullName
  findstr /M /C:"com/google/mlkit" $_.FullName
}
```

Если `findstr` ничего не вывел — зависимостей нет.

## Ограничения и anti-features

- Приложение использует **сеть только по инициативе пользователя**:
  запросы к выбранному AI-провайдеру, WebDAV и загрузка продуктов по
  штрихкоду (Open Food Facts). Собственного сервера нет.
- **Health Connect** — системный API Android, не Play Services.
- **AI-ключ** хранится в Android Keystore, в бэкап не попадает.
- F-Droid может пометить приложение как `NonFreeNet`, если посчитает
  AI-провайдеров неотделимой сетевой зависимостью. Это обсуждается в MR;
  при необходимости можно добавить flavored-сборку без AI.
