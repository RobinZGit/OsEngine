# MultiLogic Trainer — Android-оболочка (WebView + foreground-сервис + wake lock)

Это исходники APK, который скачивается из окна экспорта тренажёра вместе с HTML-файлом.
APK — не отдельный формат данных, а мобильная оболочка для **того же экспортированного
HTML-тренажёра**: он открывает HTML в `WebView`, поднимает foreground-сервис и держит
`WakeLock`, чтобы Android не усыпил экран/процесс во время тренировки.

## Что внутри

| Файл | Назначение |
|---|---|
| `app/AndroidManifest.xml` | Разрешения `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`; activity + service |
| `app/java/.../MainActivity.java` | `WebView`, выбор HTML через SAF, `PowerManager.WakeLock`, `FLAG_KEEP_SCREEN_ON` |
| `app/java/.../TrainerKeepAliveService.java` | Foreground-сервис с постоянным уведомлением и `PARTIAL_WAKE_LOCK` |
| `app/res/...` | Тёмная тема, кнопки «Открыть HTML» и «Сон: заблокирован», иконка уведомления |
| `build-apk.ps1` | Сборка без Gradle: `aapt2 → javac → d8 → jar → zipalign → apksigner` |
| `trainer-debug.jks` | Debug-ключ для подписи (пароль `android`), создаётся при первой сборке |

## Сборка

Нужны **JDK 17** и **Android SDK** с `platforms;android-34` и `build-tools;34.0.0`.

```powershell
# переменные можно не задавать, если JAVA_HOME и ANDROID_SDK_ROOT/ANDROID_HOME уже выставлены
.\build-apk.ps1 -JavaHome 'C:\jdk-17' -SdkRoot 'C:\Android\sdk'
```

Результат по умолчанию:

```
..\..\web\src\assets\apk\multilogic-trainer.apk
```

`versionCode`/`versionName` берутся из `installer/BUILD_NUMBER` (`1.0.<build>`), их можно
переопределить параметрами `-VersionCode` и `-VersionName`.

## Как пользоваться

1. В веб-тренажёре нажать **Экспорт** → **Скачать HTML**.
2. Там же нажать **Скачать APK для Android** и установить APK (разрешить установку из
   неизвестных источников).
3. Открыть скачанный `trainer_*.html` в приложении: кнопка **«Открыть HTML»** или
   «Открыть с помощью» → **MultiLogic Trainer** из проводника.
4. Приложение автоматически поднимает foreground-сервис и wake lock. Кнопка
   **«Сон: заблокирован»** переключает удержание, если нужно дать экрану погаснуть.

## Подпись

`trainer-debug.jks` — **публичный debug-ключ** (пароль `android`, alias `trainer`).
Он нужен только для того, чтобы обновления APK ставились поверх предыдущей версии.
Для публикации в Google Play используйте собственный release-keystore и не коммитьте его.

## Ограничения

- На Android 13+ прямое чтение папки `Downloads` недоступно без SAF — используйте кнопку
  «Открыть HTML» (системный выбор файла).
- Приложение не загружает данные с сервера: HTML-файл самодостаточен.
- Foreground-сервис типа `dataSync` — компромисс для sideload-сборки; для Play может
  потребоваться обоснование типа сервиса.
