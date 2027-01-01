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
drags() {
    defaults write $id screenshots -bool false
    # 다른 앱에서 파일을 끌어다 놓고, 꺼내고, AirDrop 칸에 놓아 본다
    xcrun swiftc scripts/drag.swift -o build/drag
    mkdir -p build/drop
    cp README.md install.sh docs/icon.png build/drop/
    drag() { echo "== $1" >>"$out/drag.txt"; shift; limit 15 build/drag "$@" >>"$out/drag.txt"; }
    TEUM_SCENE=drag build/Teum.app/Contents/MacOS/Teum 2>>"$out/drag.txt" &
    sleep 4
    (sleep 4.6; screencapture -x "$out/drag-near.png") &
    drag "drop on the shelf" in "$PWD/build/drop/README.md" 330 110
    sleep 1
    drag "drop right on the closed notch" in "$PWD/build/drop/install.sh" 512 12
    sleep 1
    (sleep 4.6; screencapture -x "$out/drag-airdrop.png") &
    drag "drop on AirDrop" in "$PWD/build/drop/icon.png" 778 90
    sleep 2
    screencapture -x "$out/airdrop.png"
    pkill -x Teum; sleep 1
    TEUM_FILL=1 TEUM_SCENE=tab:2 build/Teum.app/Contents/MacOS/Teum 2>>"$out/drag.txt" &
    sleep 5
    drag "take a file out" out 254 90
    pkill -x Teum; sleep 1
    TEUM_FILL=1 TEUM_SCENE=tab:2 build/Teum.app/Contents/MacOS/Teum 2>>"$out/drag.txt" &
    sleep 5
    (sleep 4.6; screencapture -x "$out/drag-own.png") &
    drag "from the shelf to AirDrop" out 254 90 778 90
    sleep 2
    screencapture -x "$out/airdrop-own.png"
    pkill -x Teum
    sleep 1
}
clicks() {
    xcrun swiftc scripts/drag.swift -o build/drag
    defaults write $id screenshots -bool false
    click() { echo "== $1" >>"$out/click.txt"; build/drag click "$2" "$3"; limit 20 screencapture -x "$out/click-$((++shot)).png"; }
    shot=0
    TEUM_FILL=1 TEUM_SCENE=click:2 TEUM_PICTURE="$PWD/docs/hero.png" build/Teum.app/Contents/MacOS/Teum 2>>"$out/click.txt" &
    sleep 5
    click "copy the words in a picture" 423 129
    click "choose the first file" 254 100
    click "remove it" 778 170
    click "choose a file" 254 100
    click "press the empty part" 620 100
    click "choose again" 254 100
    click "cancel" 226 15
    pkill -x Teum; sleep 1
    TEUM_FILL=1 TEUM_SCENE=click:5 build/Teum.app/Contents/MacOS/Teum 2>>"$out/click.txt" &
    sleep 5
    click "choose a clip" 333 69
    click "choose another" 430 100
    click "cancel" 226 15
    pkill -x Teum
}
if [ "${1:-}" = click ]; then
    defaults delete $id 2>/dev/null
    defaults write $id language -int 1
    defaults write $id imported -bool true
    clicks
    exit 0
fi
if [ "${1:-}" = drag ]; then
    defaults delete $id 2>/dev/null
    defaults write $id language -int 1
    defaults write $id imported -bool true
    sw_vers -productVersion >"$out/drag.txt"
    drags
    exit 0
fi
if [ "${1:-}" = check ]; then
    defaults delete $id 2>/dev/null
    defaults write $id language -int 1
    defaults write $id imported -bool true
    still() { # 이름 장면
        TEUM_FILL=1 TEUM_SCENE="$2" build/Teum.app/Contents/MacOS/Teum &
        sleep 5
        limit 20 screencapture -x "$out/$1.png"
        pkill -x Teum
        sleep 1
    }
    still mirror tab:3
    TEUM_MIRROR=denied still mirror-denied tab:3
    still timer tab:1
    still levels settings:5
    still shelf tab:2
    still pick-shelf pick:2
    still pick-clips pick:5
    TEUM_SILENT=1 still closed none
    drags
    clicks
    for try in 1 2 3; do        # 녹화 프로그램이 가끔 멈춘다
        TEUM_FILL=1 TEUM_SCENE=gems TEUM_DELAY=2.5 TEUM_PICTURE="$PWD/docs/hero.png" build/Teum.app/Contents/MacOS/Teum &
        sleep 1
        limit 32 screencapture -v -V 20 "$out/gems.mov"
        pkill -x Teum
        sleep 1
        [ -s "$out/gems.mov" ] && break
    done
fi
# 버튼을 하나씩 눌러 본다
defaults delete $id 2>/dev/null
defaults write $id language -int 1
defaults write $id imported -bool true
TEUM_SILENT=1 TEUM_FILL=1 TEUM_SCENE=check limit 100 build/Teum.app/Contents/MacOS/Teum 2>&1 | tee "$out/check.txt"
if [ "${1:-}" = check ]; then
    saw() { grep -qF "$2" "$out/drag.txt" && echo "PASS $1" || echo "FAIL $1"; }
    {
        saw "files land on the shelf" 'shelf ["README.md", "install.sh"]'
        saw "a file dropped on AirDrop is sent" 'airdrop ["icon.png"]'
        saw "files come out of the shelf" 'box: received ["Notes.app"]'
        saw "a shelf file dropped on AirDrop is sent" 'airdrop ["Notes.app"]'
    } | tee -a "$out/check.txt"
    exit 0
fi
film ko 1 || film ko 1
film en 2 || film en 2
ls -la "$out"
