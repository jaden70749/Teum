#!/bin/bash
# Teum에 쓸 고정 서명 키를 만든다. 저장소 주인이 맥에서 처음 한 번만 실행한다.
#   curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/scripts/make-signing-key.sh | bash
# 키는 클립보드에만 담고 파일로 남기지 않는다. 깃허브 비밀 값에 붙여 넣으면 끝이다.
set -euo pipefail
main() {
    [ "$(uname)" = "Darwin" ] || { echo "맥에서 실행" >&2; exit 1; }
    umask 077
    temp=$(mktemp -d)
    trap 'rm -rf "$temp"' EXIT
    cat > "$temp/info" <<'C'
[req]
distinguished_name = name
x509_extensions = use
prompt = no
[name]
CN = Teum
[use]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
C
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$temp/info" -keyout "$temp/key" -out "$temp/cert" 2>/dev/null
    # 클립보드 기록 앱이 저장하지 않도록 비밀이라고 표시한다
    KEY=$(cat "$temp/key" "$temp/cert" | base64 | tr -d '\n') osascript -l JavaScript >/dev/null <<'J'
ObjC.import("AppKit")
const key = $.NSProcessInfo.processInfo.environment.objectForKey("KEY")
const board = $.NSPasteboard.generalPasteboard
board.clearContents
board.setStringForType(key, "public.utf8-plain-text")
board.setStringForType($(""), "org.nspasteboard.ConcealedType")
J
    echo
    echo "키를 클립보드에 복사함. 열린 깃허브 화면에서:"
    echo "  1. Name   : SIGNING_KEY"
    echo "  2. Secret : ⌘V로 붙여넣기"
    echo "  3. Add secret 누르기"
    echo
    echo "이 키는 다른 곳에 붙여 넣거나 남에게 보내지 말 것."
    open "https://github.com/jaden70749/Teum/settings/secrets/actions/new"
}
main
