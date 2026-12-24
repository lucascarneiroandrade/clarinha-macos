#!/bin/bash
# Monta dist/Clarinha.app (versão otimizada, ícone, sem ícone no Dock, assinatura local).
#   tools/make_app.sh             só monta em dist/
#   tools/make_app.sh --instalar  monta e copia para /Applications (substitui a versão anterior)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="1.0"
APP="dist/Clarinha.app"

# universal: roda em Mac com Apple Silicon e com Intel
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
BIN="$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Clarinha"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Clarinha"

# ícone: a própria Clarinha desenha o .iconset, o iconutil transforma em .icns
ICONSET="$(mktemp -d)/Clarinha.iconset"
"$BIN" --icone "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Clarinha.icns"
rm -rf "$(dirname "$ICONSET")"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>               <string>Clarinha</string>
    <key>CFBundleDisplayName</key>        <string>Clarinha</string>
    <key>CFBundleIdentifier</key>         <string>local.clarinha</string>
    <key>CFBundleExecutable</key>         <string>Clarinha</string>
    <key>CFBundleIconFile</key>           <string>Clarinha</string>
    <key>CFBundlePackageType</key>        <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>${VERSION}</string>
    <key>CFBundleVersion</key>            <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>     <string>13.0</string>
    <key>LSUIElement</key>                <true/>
    <key>NSHighResolutionCapable</key>    <true/>
</dict>
</plist>
PLIST

# assinatura local (ad-hoc): o macOS exige alguma assinatura para abrir ao iniciar
codesign --force --sign - "$APP"
# zip para publicar (ditto preserva a assinatura e os atributos do app)
ditto -c -k --keepParent "$APP" "dist/Clarinha-macOS.zip"
echo "Montado: $APP (e dist/Clarinha-macOS.zip)"

if [[ "${1:-}" == "--instalar" ]]; then
    osascript -e 'tell application id "local.clarinha" to quit' 2>/dev/null || true
    rm -rf "/Applications/Clarinha.app"
    cp -R "$APP" "/Applications/Clarinha.app"
    echo "Instalado: /Applications/Clarinha.app"
fi
