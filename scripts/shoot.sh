#!/bin/bash
# README에 쓰는 그림을 찍는다. GitHub의 맥에서 돌린다 (.github/workflows/screenshots.yml).
set -uo pipefail
cd "$(dirname "$0")/.."
out=build/shots
mkdir -p "$out"
id=io.github.jaden70749.teum
xcrun swiftc scripts/wallpaper.swift -o build/wallpaper
# 아래쪽 독은 숨겨 둔다
defaults write com.apple.dock autohide -bool true
killall Dock
xcrun swift scripts/display.swift
sleep 3
build/wallpaper "$PWD/build/wallpaper.png"

shoot() { # 이름 장면 언어(1 한국어, 2 영어) 달력(0 종이, 1 기본)
    defaults write $id language -int "$3"
    defaults write $id calendarStyle -int "$4"
    TEUM_FILL=1 TEUM_SCENE="$2" build/Teum.app/Contents/MacOS/Teum &
    sleep 5
    screencapture -x "$out/$1.png"
    pkill -x Teum
    sleep 1
}
film() { # 이름 장면 초
    defaults write $id language -int 2
    TEUM_FILL=1 TEUM_SCENE="$2" TEUM_DELAY=2.5 build/Teum.app/Contents/MacOS/Teum &
    sleep 1.5
    screencapture -v -V "$3" "$out/$1.mov"
    pkill -x Teum
    sleep 1
}
defaults write $id widgets -array music clock
defaults write $id memo "Groceries: milk, eggs, coffee
Call the dentist on Monday"
system_profiler SPDisplaysDataType | grep -i resolution
shoot closed "" 2 0
shoot home notch 2 0
shoot home-ko notch 1 0
shoot home-plain notch 2 1
for tab in 1 2 5; do shoot "tab-$tab" "tab:$tab" 2 0; done
for page in 0 1 2 3 4 5 6 7 8; do shoot "settings-$page" "settings:$page" 2 0; done
defaults write $id widgets -array timer clock agenda awake
shoot home-widgets notch 2 0
defaults write $id widgets -array music clock
film tour tour 14
cp build/Teum.iconset/icon_256x256.png "$out/icon.png"
ls -la "$out"
