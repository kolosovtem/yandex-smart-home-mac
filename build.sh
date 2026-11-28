#!/bin/bash
# Сборка «Умный дом Yandex.app» и установка в ~/Applications
set -e
cd "$(dirname "$0")"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Нужны Command Line Tools. Сейчас откроется установщик — после установки запустите build.sh ещё раз."
  xcode-select --install
  exit 1
fi

APP="Умный дом Yandex.app"
ARCH="$(uname -m)"
rm -rf build
mkdir -p "build/$APP/Contents/MacOS" "build/$APP/Contents/Resources"

echo "Компиляция…"
swiftc -O -parse-as-library \
  -target "$ARCH-apple-macos13.0" \
  -o "build/$APP/Contents/MacOS/YandexHome" \
  Sources/YandexHome.swift

cp Info.plist "build/$APP/Contents/Info.plist"
codesign --force --deep --sign - "build/$APP"

mkdir -p "$HOME/Applications"
pkill -x YandexHome 2>/dev/null || true
rm -rf "$HOME/Applications/$APP" "$HOME/Applications/Умный дом.app"
cp -R "build/$APP" "$HOME/Applications/"
open "$HOME/Applications/$APP"
echo "Готово: значок домика появился в строке меню."
