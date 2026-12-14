@echo off
chcp 65001 >nul
title PapuaLogistik Digital - Server Lokal Live Demo (Port 8080)

echo ========================================================
echo   PAPUALOGISTIK DIGITAL - SERVER LOKAL LIVE DEMO
echo ========================================================
echo.
echo [Info] Alamat IP Laptop (pilih IP Hotspot / Wi-Fi Anda):
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /i "IPv4"') do (
    for /f "tokens=1" %%b in ("%%a") do echo    - http://%%b:8080
)
echo.
echo [Info] Menjalankan server cloud lokal di port 8080...
echo        Tekan Ctrl+C untuk menghentikan server.
echo ========================================================
echo.

cd /d "%~dp0server"
if errorlevel 1 (
    echo [ERROR] Folder "server" tidak ditemukan.
    pause
    exit /b 1
)

where dart >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Perintah "dart" tidak ditemukan di PATH.
    echo         Pastikan Dart / Flutter SDK sudah terpasang dan masuk ke PATH.
    pause
    exit /b 1
)

dart run bin/server.dart --mode cloud --port 8080 --seed-demo %*
echo.
pause
