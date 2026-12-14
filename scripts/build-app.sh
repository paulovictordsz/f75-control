#!/bin/zsh
# Compila o F75 Control e instala em ~/Applications/F75 Control.app
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product F75Control
swift build -c release --product f75

APP="dist/F75 Control.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/F75Control "$APP/Contents/MacOS/F75Control"
cp .build/release/f75 "dist/f75"

# Ícone: assets/icon-1024.png (gerado por scripts/make-icon.swift) -> AppIcon.icns
if [[ ! -f assets/icon-1024.png ]]; then
  mkdir -p assets
  swift scripts/make-icon.swift Sources/F75Kit/Layout.swift assets/icon-1024.png
fi
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s assets/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) assets/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>F75 Control</string>
  <key>CFBundleDisplayName</key><string>F75 Control</string>
  <key>CFBundleIdentifier</key><string>local.f75control</string>
  <key>CFBundleExecutable</key><string>F75Control</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Uso pessoal</string>
</dict>
</plist>
PLIST

# Requisito fixo pelo identificador: assim a permissão de Monitoramento de
# Entrada continua valendo depois de recompilar (a assinatura ad-hoc muda a cada build).
codesign --force --sign - -r='designated => identifier "local.f75control"' "$APP" >/dev/null
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/F75 Control.app"
cp -R "$APP" "$HOME/Applications/"
echo "Instalado em ~/Applications/F75 Control.app"
