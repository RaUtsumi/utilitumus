#!/bin/bash
# Оформление уже созданного пакета до подписи. Исходные заголовки нужны сайту.
set -euo pipefail
app="$1"
name="$(basename "$app" .app)"
info="$app/Contents/Info.plist"
resources="$app/Contents/Resources"
title="$(plutil -extract CFBundleDisplayName raw -o - "$info")"
english="$(plutil -extract "$title.0" raw -o - Resources/Translations/kit.json)"
display="Utilitumus $english"
[ -z "${2:-}" ] || display="$display dev"

# Finder применяет локализованное имя, только если базовое совпадает с именем .app.
# Единственная локализация метаданных не зависит от языка интерфейса утилиты.
plutil -replace CFBundleDisplayName -string "$name" "$info"
plutil -replace CFBundleDevelopmentRegion -string en "$info"
# NSPortName службы «Прочитать вслух» должен совпадать с коротким именем Speak.
if [ "$name" != Speak ]; then
  plutil -replace CFBundleName -string "$display" "$info"
fi
mkdir -p "$resources/en.lproj"
strings="$resources/en.lproj/InfoPlist.strings"
plutil -create xml1 "$strings"
plutil -insert CFBundleDisplayName -string "$display" "$strings"
cp "Resources/AppIcons/$name.icns" "$resources/AppIcon.icns"
plutil -replace CFBundleIconFile -string AppIcon "$info"
