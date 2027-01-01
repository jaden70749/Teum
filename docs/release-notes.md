**Fixed**

- Volume and brightness now always show in the notch, with or without Accessibility access.
- When you grant Accessibility access, Teum restarts itself if that's what it takes to hide the Mac's own display.
- The access button in Settings repairs a permission left over from an older version.

**Install or update**

```bash
curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/install.sh | bash
```

Teum isn't notarized by Apple yet. If you download the zip yourself, open it once and then click **Open Anyway** in System Settings › Privacy & Security.

Works on macOS 12 or later, on Apple silicon and Intel.

---

**고친 것**

- 손쉬운 사용 권한이 풀리면 노치의 음량·밝기 표시까지 사라지던 문제
- 권한을 켜도 Teum이 알아채지 못하던 문제. 필요하면 스스로 다시 켜짐
- 예전 버전에 준 권한이 남아 통하지 않을 때, 설정의 권한 버튼으로 해결
