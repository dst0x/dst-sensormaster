@echo off
setlocal
cd /d %~dp0
echo Membangun Sensor Modbus untuk Windows...
where flutter >nul 2>nul
if errorlevel 1 (
  echo Flutter tidak ditemukan di PATH.
  echo Install Flutter dan Visual Studio 2022 dengan workload Desktop development with C++.
  pause
  exit /b 1
)
flutter config --enable-windows-desktop
flutter pub get
if errorlevel 1 goto :gagal
flutter build windows --release
if errorlevel 1 goto :gagal
echo.
echo Selesai. Hasilnya di build\windows\x64\runner\Release\
echo Jalankan sensor_modbus.exe dari folder tersebut.
explorer build\windows\x64\runner\Release
pause
exit /b 0
:gagal
echo Build gagal. Periksa pesan di atas.
pause
exit /b 1
