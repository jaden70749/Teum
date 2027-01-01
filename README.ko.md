<div align="center">

<img src="docs/icon.png" width="112" alt="Teum 아이콘">

# Teum 틈

**맥에 남는 틈을 위젯으로.**

비어 있던 맥북 노치에 음악, 달력, 타이머를.

[English](README.md) · [설치](#설치) · [버그 알려 주기](https://github.com/jaden70749/Teum/issues)

<img src="docs/hero-ko.png" width="860" alt="노치에서 음악과 달력이 펼쳐진 모습">

</div>

## 설치

터미널에 붙여 넣기:

```bash
curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/install.sh | bash
```

최신 버전 다운로드부터 실행까지 한 번에. 업데이트도 같은 명령어. 암호 입력 없음. [스크립트 내용](install.sh) 공개.

<details>
<summary>직접 받아서 설치하기</summary>

1. [최신 릴리스](https://github.com/jaden70749/Teum/releases/latest)에서 **Teum.zip** 다운로드 후 압축을 풀고 응용 프로그램 폴더로 이동
2. 한 번 실행. 아직 애플 공증 전이라 확인할 수 없다는 안내가 표시됨
3. **시스템 설정 › 개인정보 보호 및 보안** 아래쪽의 **그래도 열기** 클릭

</details>

## Hello

처음 켜면 노치가 아래로 늘어나며 나타나는 hello. 위젯과 색도 그 안에서 바로 선택.

<div align="center"><img src="docs/welcome-ko.gif" width="760" alt="노치가 늘어나며 hello가 써지고 위젯을 고르는 모습"></div>

다시 보기: **설정 › 정보 › 처음 안내**

## 노치 안에

<div align="center"><img src="docs/notch.gif" width="760" alt="노치가 펼쳐지는 모습"></div>

<table>
<tr>
<td width="50%"><img src="docs/widgets.png" alt="타이머, 달력, 다음 일정, 잠들지 않기가 놓인 홈"></td>
<td width="50%"><img src="docs/timer.png" alt="타이머"></td>
</tr>
<tr>
<td><img src="docs/shelf.png" alt="파일이 담긴 보관함"></td>
<td><img src="docs/clipboard.png" alt="클립보드"></td>
</tr>
</table>

| | |
|---|---|
| **홈** | 음악, 달력, 타이머, 다음 일정, 거울, 클립보드, 잠들지 않기 중에서 골라 놓기 |
| **타이머** | 타이머와 뽀모도로. 접어 두어도 노치 옆에 남은 시간 표시 |
| **보관함** | 파일을 노치에 떨어뜨려 두고 나중에 꺼내기. AirDrop 칸에 놓으면 바로 전송. 새 스크린샷 자동 저장 |
| **거울** | 화상 회의 전에 얼굴 확인하기 |
| **클립보드** | 최근에 복사한 항목, 클릭으로 다시 사용 |
| **메모** | 짧은 메모. 기본은 꺼짐, 설정 › 화면 구성에서 켜기 |
| **이어폰** | 연결하면 노치 양옆에 이름과 배터리 |
| **밝기와 음량** | 노치에 표시하고, 원하면 맥의 기본 표시를 숨기기 |

노치가 없는 맥에서는 화면 위쪽에 작은 노치 표시.

## 숨은 기능

- **접힌 노치를 옆으로 쓸어** 곡 넘기기, **⌥ 클릭**으로 재생과 일시 정지
- **사진 속 글자 복사.** 보관함에 담은 사진 위의 버튼 클릭. 모두 맥 안에서 처리, 외부 전송 없음
- `12,500 * 3 + 800` 같은 **계산식을 복사하면** 클립보드에 답 표시
- `#FF6B7D` 같은 **색을 복사하면** 미리 보기와 `rgb()` 변환
- **한/영을 바꾸거나 Caps Lock을 누르면** 노치에 현재 상태 표시
- 다음 일정 위젯에서 **Zoom, Meet, Teams 회의** 바로 참여
- **타이머를 쓸어** 시간 맞추기, 끝나는 시각 표시

전체 목록: **설정 › 숨은 기능**

## 내 마음대로

펼친 노치의 톱니바퀴 또는 노치 오른쪽 클릭으로 설정 열기. 위젯과 탭 순서, 강조 색, 펼치는 느낌, 달력 모양, 위젯 배경, 노치 테두리 변경 가능.

<table>
<tr>
<td width="50%"><img src="docs/layout.png" alt="배치 설정"></td>
<td width="50%"><img src="docs/appearance.png" alt="모양 설정"></td>
</tr>
</table>

## 권한

모두 선택 사항. 허용하지 않으면 해당 기능만 제외.

| 권한 | 쓰는 곳 |
|---|---|
| **손쉬운 사용** | 맥의 밝기·음량 표시 대신하기, 클립보드 화면에서 바로 붙여넣기 |
| **캘린더** | 다음 일정 보여 주기 |
| **카메라** | 거울. 저장과 전송 없음 |
| **자동화** | Spotify나 Apple Music의 노래 틀고 조절하기 |

업데이트해도 권한 유지. 1.2.6 이하에서 올릴 때만 손쉬운 사용 권한을 한 번 더 켜기.

## 개인정보

가입과 사용 기록 수집 없음. 인터넷 사용은 아래 두 가지뿐이고, 둘 다 설정에서 끄기 가능.

- **앨범 사진:** 음악 앱이 사진을 주지 않으면 곡 제목과 가수를 Apple 음악 검색으로 전송
- **업데이트 확인:** GitHub에서 최신 버전 확인. 설치는 업데이트를 클릭할 때만

클립보드 기록은 저장하지 않으며 앱 종료 시 삭제.

## 알아 두기

- 아직 초기 버전. 문제 제보는 스크린샷, macOS 버전과 함께 [이슈](https://github.com/jaden70749/Teum/issues)로
- 재생 중인 음악을 읽거나 창을 노치에 고정하는 공식 기능이 macOS에 없어 비공개 기능 사용. macOS 업데이트 후 작동하지 않을 수 있음

## 지우기

설정에서 Teum을 끈 다음 실행:

```bash
rm -rf /Applications/Teum.app ~/Applications/Teum.app
defaults delete io.github.jaden70749.teum
```

## 직접 빌드하기

Xcode 또는 명령어 도구 필요:

```bash
git clone https://github.com/jaden70749/Teum.git
cd Teum
scripts/build.sh
open build/Teum.app
```

## 라이선스

[MIT 라이선스](LICENSE) 오픈소스. 사용, 수정, 배포 자유.
