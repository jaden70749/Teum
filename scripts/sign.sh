#!/bin/bash
# 앱에 서명한다:  scripts/sign.sh build/Teum.app
# SIGNING_KEY가 있으면 언제나 같은 인증서로 서명해서, 업데이트해도 맥이 준 권한이 그대로 남는다.
# 없으면 임시 서명을 한다. 그러면 업데이트할 때마다 손쉬운 사용 권한을 다시 켜야 한다.
set -euo pipefail
app="$1"
if [ -z "${SIGNING_KEY:-}" ]; then
    codesign --force --sign - "$app"
    echo "Signature: temporary"
else
    umask 077
    temp=$(mktemp -d)
    chain="$temp/teum.keychain-db"
    # 키체인은 찾는 목록에 있어야 쓸 수 있다. 쓰고 나면 목록을 원래대로 돌려놓는다.
    chains=()
    while IFS= read -r line; do chains+=("$line"); done < <(security list-keychains -d user | sed 's/^ *"//; s/"$//')
    trap 'security list-keychains -d user -s "${chains[@]}"; security delete-keychain "$chain" >/dev/null 2>&1 || true; rm -rf "$temp"' EXIT
    pass=$(uuidgen)
    printf %s "$SIGNING_KEY" | base64 -D > "$temp/key.pem"
    /usr/bin/openssl pkcs12 -export -in "$temp/key.pem" -out "$temp/key.p12" -passout "pass:$pass"
    security create-keychain -p "$pass" "$chain"
    security unlock-keychain -p "$pass" "$chain"
    security import "$temp/key.p12" -k "$chain" -P "$pass" -T /usr/bin/codesign >/dev/null
    security set-key-partition-list -S apple-tool:,apple: -s -k "$pass" "$chain" >/dev/null
    security list-keychains -d user -s "$chain" "${chains[@]}"
    print=$(/usr/bin/openssl x509 -in "$temp/key.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
    codesign --force --sign "$print" --keychain "$chain" "$app"
    echo "Signature: fixed, $print"
fi
codesign --verify --strict "$app"
