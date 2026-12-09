# Just Workout

<img src="assets/branding/just_workout_logo.png" alt="Just Workout" width="480" />

Android-Prototyp mit durchsuchbarem Offline-Katalog und eigenen Studiogeräten. Geräte und optionale Fotos werden im privaten App-Speicher gespeichert.

Die geplanten Funktionen stehen im [Umsetzungsplan](UMSETZUNGSPLAN.md).

## Android aus einem frischen Checkout bauen

Der Android-Build wurde mit Flutter 3.50.2, JDK 21 und Android SDK 36 geprüft. Richte Flutter und das Android-SDK ein. Die folgenden Befehle gelten im Projektordner.

```powershell
flutter pub get
flutter analyze lib test
flutter test
flutter build apk --release
```

## Android mit den lokalen Windows-Werkzeugen bauen

Flutter, OpenJDK und das Android-SDK liegen auf dem eingerichteten Rechner unter `.local-tools`. Die folgenden Einstellungen gelten für die aktuelle PowerShell-Sitzung im Projektordner.

```powershell
$fitnessTools = Join-Path (Get-Location).Path '.local-tools'
$fitnessFlutter = Join-Path $fitnessTools 'flutter\bin\flutter.bat'
$env:JAVA_HOME = Join-Path $fitnessTools 'jdk-21.0.13.1+2'
$env:ANDROID_HOME = Join-Path $fitnessTools 'android-sdk'
$env:ANDROID_USER_HOME = Join-Path $env:ANDROID_HOME '.android-user'
$env:GRADLE_USER_HOME = Join-Path $fitnessTools 'gradle'
$env:PUB_CACHE = Join-Path $fitnessTools 'pub-cache'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'

& $fitnessFlutter pub get
& $fitnessFlutter analyze lib test
& $fitnessFlutter test
& $fitnessFlutter build apk --release
```

Die APK für den lokalen Test liegt nach dem Build unter `build/app/outputs/flutter-apk/app-release.apk`.
