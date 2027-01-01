<div align="center">

<img src="docs/icon.png" width="112" alt="Teum 아이콘">

# Teum 틈

**맥에 남는 틈을 위젯으로.**

비어 있던 맥북 노치를 누르면 음악, 달력, 타이머가 펼쳐져요.

[English](README.md) · [다운로드](https://github.com/jaden70749/Teum/releases/latest) · [버그 알려 주기](https://github.com/jaden70749/Teum/issues)

<img src="docs/hero-ko.png" width="860" alt="노치에서 음악과 달력이 펼쳐진 모습">

</div>

## 설치

터미널에 붙여 넣으세요.

```bash
curl -fsSL https://raw.githubusercontent.com/jaden70749/Teum/main/install.sh | bash
```

끝이에요. 최신 버전을 받아 확인하고, 응용 프로그램에 넣어서 켜 줘요. 업데이트할 때도 같은 줄을 다시 실행하면 돼요. 암호는 묻지 않고, [스크립트 내용](install.sh)을 먼저 볼 수도 있어요.

<details>
<summary>직접 받아서 설치하기</summary>

1. [최신 릴리스](https://github.com/jaden70749/Teum/releases/latest)에서 **Teum.zip**을 받아 풀고, Teum을 응용 프로그램 폴더로 옮기세요.
2. 한 번 여세요. 아직 애플의 공증을 받지 않아서 확인할 수 없다는 안내가 나와요.
3. **시스템 설정 › 개인정보 보호 및 보안**에서 아래로 내려 **그래도 열기**를 누르세요.

</details>

## Hello

Teum을 처음 켜면 노치가 아래로 쭉 늘어나면서 hello가 써져요. 그 안에서 위젯과 색을 고르면 바로 위에서 바뀌는 걸 볼 수 있어요.

<div align="center"><img src="docs/welcome-ko.gif" width="760" alt="노치가 늘어나며 hello가 써지고 위젯을 고르는 모습"></div>

다시 보고 싶으면 **설정 › 정보 › 처음 안내**에서 열 수 있어요.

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
| **타이머** | 타이머와 뽀모도로. 접어 두어도 노치 옆에 남은 시간이 보여요 |
| **보관함** | 파일을 노치에 떨어뜨려 두고 나중에 꺼내기. 새 스크린샷도 들어와요 |
| **거울** | 화상 회의 전에 얼굴 확인하기 |
| **클립보드** | 최근에 복사한 것. 누르면 다시 쓸 수 있어요 |
| **메모** | 짧은 메모. 처음에는 꺼져 있고, 설정의 화면 구성에서 켜요 |
| **이어폰** | 연결하면 노치 양옆에 이름과 배터리 |
| **밝기와 음량** | 노치에 표시하고, 원하면 맥의 기본 표시를 숨기기 |

노치가 없는 맥에서는 화면 위쪽에 작은 노치를 그려 줘요.

## 이런 것도 돼요

- **접힌 노치를 옆으로 쓸면** 곡이 넘어가고, **⌥를 누른 채 누르면** 재생하고 멈춰요.
- **사진 속 글자를 복사해요.** 스크린샷을 보관함에 담고 사진 위의 버튼을 누르세요. 맥 안에서만 읽고 어디에도 보내지 않아요.
- `12,500 * 3 + 800` 같은 **계산식을 복사하면** 클립보드에 답이 나와요.
- `#FF6B7D` 같은 **색을 복사하면** 색을 보여 주고 `rgb()`로 바꿔 줘요.
- **한/영을 바꾸거나 Caps Lock을 누르면** 지금 상태를 노치에 보여 줘요.
- **Zoom, Meet, Teams 회의**에 다음 일정 위젯으로 바로 들어가요.
- **타이머를 쓸어서** 시간을 맞추고, 몇 시에 끝나는지 볼 수 있어요.

모두 **설정 › 숨은 기능**에 모아 뒀어요.

## 내 마음대로

펼친 노치의 톱니바퀴를 누르거나 노치를 오른쪽 클릭하면 설정을 열 수 있어요. 위젯과 탭을 끌어서 순서를 바꾸고, 강조 색, 튀는 정도, 달력 모양, 위젯 배경, 노치 테두리를 고를 수 있어요.

<table>
<tr>
<td width="50%"><img src="docs/layout.png" alt="배치 설정"></td>
<td width="50%"><img src="docs/appearance.png" alt="모양 설정"></td>
</tr>
</table>

## 권한

모두 선택이에요. 허용하지 않아도 그 기능만 빠지고 나머지는 잘 돼요.

| 권한 | 쓰는 곳 |
|---|---|
| **손쉬운 사용** | 맥의 밝기·음량 표시 대신하기, 클립보드 화면에서 바로 붙여넣기 |
| **캘린더** | 다음 일정 보여 주기 |
| **카메라** | 거울. 저장하거나 보내지 않아요 |
| **자동화** | Spotify나 Apple Music의 노래 틀고 조절하기 |

업데이트하면 macOS가 손쉬운 사용 권한을 잊어서 다시 켜야 할 수 있어요.

## 개인정보

가입도, 사용 기록 수집도 없어요. 인터넷은 두 가지에만 쓰고, 설정에서 둘 다 끌 수 있어요.

- **앨범 사진:** 음악 앱이 사진을 주지 않으면 곡 제목과 가수를 Apple 음악 검색에 보내요.
- **업데이트 확인:** GitHub에 최신 버전을 물어봐요. 업데이트를 누르기 전에는 설치하지 않아요.

클립보드 기록은 저장하지 않고, 앱을 끄면 사라져요.

## 알아 두기

- 아직 초기 버전이에요. 이상한 점이 있으면 스크린샷과 macOS 버전을 적어 [이슈](https://github.com/jaden70749/Teum/issues)로 알려 주세요.
- 재생 중인 음악을 읽거나 창을 노치에 고정하는 공식 기능이 macOS에 없어서, 공개되지 않은 기능을 써요. macOS가 업데이트되면 안 될 수도 있어요.

## 지우기

설정에서 Teum을 끄고 아래를 실행하세요.

```bash
rm -rf /Applications/Teum.app ~/Applications/Teum.app
defaults delete io.github.jaden70749.teum
```

## 직접 빌드하기

Xcode나 명령어 도구가 있으면 돼요.

```bash
git clone https://github.com/jaden70749/Teum.git
cd Teum
scripts/build.sh
open build/Teum.app
```
