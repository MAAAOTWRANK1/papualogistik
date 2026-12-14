#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "========================================================"
echo "  PAPUALOGISTIK DIGITAL - SERVER LOKAL LIVE DEMO"
echo "========================================================"
echo ""
echo "[Info] Alamat IP Laptop (pilih IP Hotspot / Wi-Fi Anda):"
if command -v hostname >/dev/null 2>&1 && hostname -I >/dev/null 2>&1; then
  for ip in $(hostname -I); do
    echo "   - http://${ip}:8080"
  done
elif command -v ipconfig >/dev/null 2>&1; then
  for iface in en0 en1; do
    ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    if [ -n "$ip" ]; then
      echo "   - http://${ip}:8080 ($iface)"
    fi
  done
fi
echo ""
echo "[Info] Menjalankan server cloud lokal di port 8080..."
echo "       Tekan Ctrl+C untuk menghentikan server."
echo "========================================================"
echo ""

if ! command -v dart >/dev/null 2>&1; then
  echo "[ERROR] Perintah 'dart' tidak ditemukan di PATH."
  echo "        Pastikan Dart / Flutter SDK sudah terpasang."
  exit 1
fi

cd "$SCRIPT_DIR/server"
exec dart run bin/server.dart --mode cloud --port 8080 --seed-demo "$@"
