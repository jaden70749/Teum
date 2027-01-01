#!/bin/bash
# Teum.app과 배포용 Teum.zip을 만든다.
#   scripts/build.sh          보통 빌드
#   scripts/build.sh --demo   README 그림을 찍을 때 쓰는 견본 데이터 빌드
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' Sources/Core/AppInfo.swift)
id=$(sed -n 's/.*static let bundleID = "\(.*\)".*/\1/p' Sources/Core/AppInfo.swift)
flags=(-O -whole-module-optimization -swift-version 5)
if [ "${1:-}" = "--demo" ]; then flags+=(-D DEMO); fi

rm -rf build
app=build/Teum.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/ko.lproj" build/Teum.iconset

echo "Teum $version"
sources=()
while IFS= read -r file; do sources+=("$file"); done < <(find Sources -name '*.swift' | sort)
for arch in arm64 x86_64; do
    xcrun swiftc "${flags[@]}" -target "$arch-apple-macos12.0" "${sources[@]}" -o "build/Teum-$arch"
done
lipo -create build/Teum-arm64 build/Teum-x86_64 -output "$app/Contents/MacOS/Teum"

mkdir -p build/icon
cp scripts/icon.swift build/icon/main.swift
xcrun swiftc Sources/Core/AppIcon.swift build/icon/main.swift -o build/icon/icon
build/icon/icon build/Teum.iconset
iconutil -c icns build/Teum.iconset -o "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$id</string>
    <key>CFBundleName</key><string>Teum</string>
    <key>CFBundleDisplayName</key><string>Teum</string>
    <key>CFBundleExecutable</key><string>Teum</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>Used to play and control songs in your music app.</string>
    <key>NSCalendarsUsageDescription</key><string>Used to show your next event in the notch.</string>
    <key>NSCalendarsFullAccessUsageDescription</key><string>Used to show your next event in the notch.</string>
    <key>NSCameraUsageDescription</key><string>Used by the mirror to show you yourself. Nothing is saved or sent.</string>
</dict>
</plist>
PLIST
cat > "$app/Contents/Resources/ko.lproj/InfoPlist.strings" <<'STRINGS'
"NSAppleEventsUsageDescription" = "고른 음악 앱의 노래를 틀고 조절하는 데 사용합니다.";
"NSCalendarsUsageDescription" = "다음 일정을 노치에 보여 주는 데 사용합니다.";
"NSCalendarsFullAccessUsageDescription" = "다음 일정을 노치에 보여 주는 데 사용합니다.";
"NSCameraUsageDescription" = "거울 기능에서 내 모습을 보여 주는 데 사용합니다. 저장하거나 보내지 않습니다.";
STRINGS
plutil -lint "$app/Contents/Info.plist" "$app/Contents/Resources/ko.lproj/InfoPlist.strings"

codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" build/Teum.zip
(cd build && shasum -a 256 Teum.zip > Teum.zip.sha256)
echo "build/Teum.zip"
