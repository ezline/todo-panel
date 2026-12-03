# 할일 (Todo)

맥 화면 왼쪽 가장자리의 색인(`할일`·`메모`)을 누르면 열리는 할일·메모 패널. macOS 전용.

## 요구 사항

- macOS 14 (Sonoma) 이상
- Xcode Command Line Tools (`xcode-select --install`)

## 설치

```sh
git clone https://github.com/ezline/todo-panel.git
cd todo-panel
scripts/install.sh
```

빌드 → `~/Applications/Todo.app` 설치 → 로그인할 때 자동 실행 등록까지 하고 바로 실행한다.
설치 직후 macOS 가 "백그라운드 항목이 추가됨" 알림을 띄울 수 있는데, 자동 실행 등록 때문이라 그대로 두면 된다.

## 쓰는 법

| 하고 싶은 것 | 방법 |
|---|---|
| 열기 | 왼쪽 가장자리 색인 클릭 (`할일` / `메모`) |
| 닫기 | 같은 색인 다시 클릭, `Esc`, 또는 패널 바깥 클릭 |
| 할일 ↔ 메모 | 열린 상태에서 다른 색인 클릭 |
| 새 줄 | 줄에서 `Enter`, 또는 칸 아래 `+` 클릭 |
| 줄 지우기 | 빈 줄에서 `Backspace`, 또는 우클릭 → 삭제 |
| 완료 | □ 클릭 → ■ (다시 누르면 취소) |
| 칸 옮기기 | 우클릭 → 오늘로 / 내일로 / 나중으로 옮기기 |
| 줄 이동 | `↑` `↓` |
| 진행 | 오늘 칸 제목 옆 `3 of 4 done`. 오늘 할 일을 다 끝내면 마지막으로 누른 체크박스에서 작은 폭죽 |
| 메모 | `Enter` 마다 점 하나. 길어서 넘어간 줄은 점 뒤 글자 위치에 맞춰 들여씀 (점은 화면에만, 파일엔 글만) |
| 종료 | 색인 우클릭 → 종료 |

## 데이터 (`~/Library/Application Support/Todo/`)

- `todo.md`: 지금 상태. `## 오늘` `## 내일` `## 나중에` 아래 `- [ ]` / `- [x] … <!-- done HH:MM -->`.
  손이나 Claude 로 고쳐도 되고, 패널을 열 때 다시 읽는다.
- `days/YYYY-MM-DD.md`: 그날 완료한 일(시각순)과 남은 일. 저장할 때마다 갱신.
- 날짜가 바뀌면: 완료한 줄은 비우고, 남은 `오늘` 아래로 어제의 `내일`을 합친다. `나중에`는 남은 것만 유지.
- `memo.md`: 메모. `days/` 에는 넣지 않는다. 지금 내용만 저장하고(지운 내용은 파일에서도 사라짐) 다 비우면 파일을 지운다.
- `days/` 는 앱이 지우지 않는다. 하루 기록을 다른 곳(노션 등)으로 옮기는 스크립트를 붙이기 좋게 남겨 둔다.

## 빌드·설치

```sh
scripts/build.sh                                   # build/Todo.app
build/Todo.app/Contents/MacOS/Todo --selftest      # 파일 형식·날짜 넘김 점검
build/Todo.app/Contents/MacOS/Todo --preview [todo|memo|celebrate|long]   # 예시 데이터로 패널만 띄움 (파일 안 씀, Ctrl+C 로 끔)
scripts/install.sh                                 # ~/Applications 설치 + 로그인 자동 실행
scripts/uninstall.sh                               # 앱·자동 실행 제거 (기록은 남김)
```

바꿀 만한 값은 `Sources/Todo/Customize.swift` 에 모여 있다.

## 구조

```
Sources/Todo/
├─ Customize.swift   데이터 폴더·패널 폭·높이 범위·색인·색·애니메이션 시간
├─ Board.swift       할일 구조, todo.md 읽기·쓰기, 날짜 넘김, 하루 기록
├─ BoardModel.swift  편집 동작·저장(0.5초 모아서, 원자적 쓰기)
├─ BoardView.swift   할일 화면, 체크박스, 입력칸, 완료 수·폭죽
├─ Memo.swift        메모 저장·화면
├─ Edge.swift        색인·패널 열고 닫기
├─ SelfTest.swift    --selftest
└─ main.swift
```

## 알려진 제한

- 주 모니터에만 뜬다.
- 패널은 기본 크기(280×440)에서 시작해 내용이 많으면 화면 높이까지 늘어난다. 화면을 넘을 만큼 많을 때만 스크롤된다.
- 끌어서 순서 바꾸기는 아직 없다.
