#!/bin/bash
# 처음 안내를 저절로 넘기며 찍는다. GitHub의 맥에서 돌린다.
set -uo pipefail
cd "$(dirname "$0")/.."
out=build/shots
mkdir -p "$out"
id=io.github.jaden70749.teum
defaults write com.apple.dock autohide -bool true
killall Dock
# 찍는 맥에는 투명도 줄이기가 켜져 있어서 끈다
defaults write com.apple.universalaccess reduceTransparency -bool false || sudo defaults write /Users/$USER/Library/Preferences/com.apple.universalaccess reduceTransparency -bool false
defaults write com.apple.universalaccess reduceMotion -bool false
killall cfprefsd SystemUIServer Dock 2>/dev/null
echo "reduceTransparency: $(defaults read com.apple.universalaccess reduceTransparency)"
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }     # 멈추면 그 시간 뒤에 끝낸다
xcrun swiftc scripts/wallpaper.swift -o build/wallpaper
limit 20 build/wallpaper "$PWD/build/wallpaper.png"
# 처음 한 번은 녹화 프로그램이 멈추기도 해서 미리 깨워 둔다
limit 20 screencapture -v -V 2 build/warm.mov
echo ready
film() { # 이름 언어(1 한국어, 2 영어)
    defaults delete $id 2>/dev/null
    defaults write $id language -int "$2"
    defaults write $id imported -bool true
    defaults write $id screenshots -bool false
    TEUM_FILL=1 TEUM_SCENE=welcome TEUM_DELAY=3 build/Teum.app/Contents/MacOS/Teum 2>"$out/times-$1.txt" &
    sleep 1
    limit 58 screencapture -v -V 44 "$out/tour-$1.mov"
    pkill -x Teum || pkill -9 -x Teum
    sleep 1
    [ -s "$out/tour-$1.mov" ]
}
# 버튼을 하나씩 눌러 본다
defaults delete $id 2>/dev/null
defaults write $id language -int 1
defaults write $id imported -bool true
TEUM_FILL=1 TEUM_SCENE=check limit 60 build/Teum.app/Contents/MacOS/Teum 2>&1 | tee "$out/check.txt"
if [ "${1:-}" = check ]; then
    # 이어폰 연결 표시와 음악이 없을 때의 모습
    clip() { # 이름 장면 초
        TEUM_SCENE="$2" TEUM_DELAY=2.5 build/Teum.app/Contents/MacOS/Teum &
        sleep 1
        limit 30 screencapture -v -V "$3" "$out/$1.mov"
        pkill -x Teum
        sleep 1
    }
    defaults write $id widgets -array music clock
    clip earbuds earbuds 9
    TEUM_SILENT=1 clip earbuds-quiet earbuds 9
    TEUM_SILENT=1 clip silent notch 5
    defaults write $id widgets -array music clock timer
    TEUM_SILENT=1 clip silent-small notch 5
    exit 0
fi
film ko 1 || film ko 1
film en 2 || film en 2
ls -la "$out"
