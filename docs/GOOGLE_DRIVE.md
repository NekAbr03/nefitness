# Google Drive для neFitness

## Что создано в Google Cloud

- Проект: **neFitness**, project ID `nefitness`.
- Google Drive API включён.
- OAuth consent screen: External, приложение `neFitness`, scope
  `https://www.googleapis.com/auth/drive.file` (non-sensitive).
- Android OAuth client: `neFitness Android`
  - package `com.nekabr.recomp`
  - SHA-1 `3A:B9:42:BA:9C:70:9D:F5:56:1C:59:16:71:C3:DD:C3:CF:7B:41:98`
  - client ID `638792229797-6l45qgbfsr1ubhi8l7sg7p43uvmh446t.apps.googleusercontent.com`
- Web OAuth client: `neFitness Web`
  - client ID `638792229797-on1jqtmspj2auebcpck2ulpka70sulot.apps.googleusercontent.com`
  - этот ID передаётся в `GoogleSignIn.initialize(serverClientId: ...)`

Client ID — не секрет, он попадает в APK. Client secret в приложении не нужен.

## Как работает в приложении

- `google_sign_in` 7.x + Drive REST API.
- scope `drive.file`: приложение видит только созданные им файлы.
- Бэкапы лежат в папке `neFitness` на Моём диске.
- Файлы шифруются, если в настройках задан пароль (AES-256-GCM).
- Автобэкап использует тихую авторизацию; если сессия истекла — пропускает
  загрузку до ручного входа.

## Статус OAuth

Сейчас publishing status = **Testing**, тестовый пользователь
`q123dbb@gmail.com`. Для личного использования этого достаточно, но Google
может требовать повторное согласие раз в 7 дней. Чтобы убрать это:

1. Опубликовать приложение (Publish app) — для non-sensitive scope проверка
   обычно не нужна.
2. Либо добавить homepage/privacy policy и авторизованный домен, если Google
   попросит.

## Если меняется подпись APK

При переходе с debug-подписи на release-keystore SHA-1 изменится. Нужно
добавить новый SHA-1 в тот же Android OAuth client или создать новый client.
Иначе Google Sign-In вернёт `clientConfigurationError`.

## Проверка

```powershell
flutter build apk --release
# установить APK, открыть Настройки → Облачный бэкап → Подключить Google Drive
```

Если Google ещё не раздал настройки (пишет «может занять от 5 минут до
нескольких часов»), повторить вход позже.
