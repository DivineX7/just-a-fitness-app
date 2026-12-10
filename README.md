# Just Workout

<img src="assets/branding/just_workout_logo.png" alt="Just Workout" width="480" />

Android prototype with a searchable offline catalog and support for custom gym equipment. Equipment entries and optional photos are stored in the app's private storage.

## Design philosophy

Just Workout is an ad-free, offline workout tracker built around minimalist product design. Every feature should make it easier to plan a workout, log a set, review progress, or take your training data to a new device.

The app uses Material Design so that navigation, buttons, and feedback feel familiar. The goal is for anyone to open the app and log a set without instructions.

Privacy by design guides how the app handles your data. You can start without an account, and your training data stays on your device.

I maintain the source code on [GitHub](https://github.com/DivineX7/just-a-fitness-app) and welcome ideas, feedback, and contributions.
You can find my other projects on [Divine Labs](https://divine-labs.link/).

## Build the Android app from a fresh checkout

The Android build was verified with Flutter 3.50.2, JDK 21, and Android SDK 36. Set up Flutter and the Android SDK, then run these commands from the project directory.

```powershell
flutter pub get
flutter analyze lib test
flutter test
flutter build apk --release
```

## Build the Android app with local Windows tools

On the configured Windows machine, Flutter, OpenJDK, and the Android SDK are in `.local-tools`. Run the following in a PowerShell session from the project directory. The environment settings apply to that session.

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

After the build, the APK for local testing is available at `build/app/outputs/flutter-apk/app-release.apk`.
