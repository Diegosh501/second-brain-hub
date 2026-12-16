#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/Second Brain Hub.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>HubIcon</string>
<key>CFBundleName</key><string>Second Brain Hub</string>
<key>CFBundleDisplayName</key><string>Second Brain Hub</string>
<key>CFBundleExecutable</key><string>HubPersonale</string>
<key>CFBundleIdentifier</key><string>local.diego.hubpersonale</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>3.0.0</string>
<key>CFBundleVersion</key><string>30</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>Mostra gli eventi del giorno selezionato nella mini agenda. Hub Personale non modifica il tuo Calendario.</string>
<key>NSLocalNetworkUsageDescription</key><string>Collega il browser del telefono al Mac solo quando generi un QR da Second Brain Hub.</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
/usr/bin/xcrun swift Artwork/RenderIcon.swift build/HubIcon.iconset
/usr/bin/iconutil --convert icns --output "$app/Contents/Resources/HubIcon.icns" build/HubIcon.iconset
/usr/bin/xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macosx14.0" Hub.swift Usage.swift Today.swift Launcher.swift Workspace.swift Agents.swift SystemAI.swift ReleasePanel.swift Published.swift HubHelp.swift Repository.swift PhonePortal.swift SystemOverview.swift Connectors.swift Extensions.swift -o "$app/Contents/MacOS/HubPersonale"
cp RILASCIO.md LICENSE THIRD-PARTY-NOTICES.md "$app/Contents/Resources/"
/usr/bin/codesign --force --sign - "$app"
