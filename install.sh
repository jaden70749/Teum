#!/bin/bash
# Teum 설치 / 업데이트
#   curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/install.sh | bash
# 최신 릴리스를 받아 확인한 뒤 응용 프로그램 폴더에 넣고 켠다. 관리자 암호는 묻지 않는다.
set -euo pipefail

base="https://github.com/jaden70749/Teum/releases/latest/download"
id="io.github.jaden70749.teum"

if defaults read -g AppleLanguages 2>/dev/null | sed -n 2p | grep -q '"*ko'; then ko=1; else ko=; fi
say() { if [ -n "$ko" ]; then printf '\033[1m▎\033[0m %s\n' "$1"; else printf '\033[1m▎\033[0m %s\n' "$2"; fi; }
fail() { say "$1" "$2" >&2; exit 1; }

# 중간에 끊겨서 반만 받아진 스크립트가 실행되지 않도록 함수로 감싼다
main() {
    [ "$(uname)" = "Darwin" ] || fail "맥에서만 쓸 수 있어요." "Teum only runs on macOS."
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 12 ] || fail "macOS 12 이상이 필요해요." "Teum needs macOS 12 or later."

    temp=$(mktemp -d)
    trap 'rm -rf "$temp"' EXIT
    say "Teum을 받는 중…" "Downloading Teum…"
    curl -fsSL "$base/Teum.zip" -o "$temp/Teum.zip" || fail "받지 못했어요. 인터넷 연결을 확인해 주세요." "Download failed. Check your connection."
    curl -fsSL "$base/Teum.zip.sha256" -o "$temp/Teum.zip.sha256" || fail "확인용 파일을 받지 못했어요." "Could not download the checksum."
    (cd "$temp" && shasum -a 256 -c Teum.zip.sha256 >/dev/null 2>&1) || fail "받은 파일이 온전하지 않아요. 다시 해 주세요." "The download is damaged. Please try again."
    ditto -x -k "$temp/Teum.zip" "$temp"
    codesign --verify --strict "$temp/Teum.app" || fail "앱이 온전하지 않아요." "The app is damaged."

    folder="/Applications"
    [ -w "$folder" ] || folder="$HOME/Applications"
    [ -d "$HOME/Applications/Teum.app" ] && folder="$HOME/Applications"
    mkdir -p "$folder"
    updating=
    [ -d "$folder/Teum.app" ] && updating=1
    pkill -x Teum 2>/dev/null && sleep 1 || true
    rm -rf "$folder/Teum.app"
    ditto "$temp/Teum.app" "$folder/Teum.app"
    # 예전 버전에 준 권한은 새 버전에 통하지 않으므로, Teum의 기록만 지워서 새로 물어보게 한다
    if [ -n "$updating" ]; then tccutil reset Accessibility "$id" >/dev/null 2>&1 || true; fi
    open "$folder/Teum.app"

    say "다 됐어요! $folder/Teum.app" "Done! $folder/Teum.app"
    say "노치를 누르면 펼쳐져요. 설정은 노치를 오른쪽 클릭하면 나와요." "Click the notch to open it. Right-click it for Settings."
}
main
