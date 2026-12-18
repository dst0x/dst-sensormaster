# Cara Build — dst-sensormaster

Prasyarat: Flutter SDK stabil (Dart ^3.14). `flutter pub get` dulu.

## Android (APK sideload)

```bash
flutter build apk --release
# hasil: build/app/outputs/flutter-apk/app-release.apk
```

## Ubuntu / Linux

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev
flutter config --enable-linux-desktop
flutter build linux --release
# hasil: build/linux/x64/release/bundle/ (executable + data/ + lib/)
sudo usermod -aG dialout $USER   # sekali, lalu logout/login ulang
```

## Windows (di PC Windows)

```powershell
flutter config --enable-windows-desktop
flutter build windows --release
# hasil: build\windows\x64\runner\Release\
```

Adapter USB-to-RS485 muncul sebagai port COM.

## Uji

```bash
dart format lib test
flutter analyze
flutter test
```
