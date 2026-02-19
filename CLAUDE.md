# SingPractice - CLAUDE.md

## Project Overview

**SingPractice** is an iOS singing practice application built with SwiftUI. It provides real-time pitch detection feedback while playing a backing track and a MIDI reference, allowing users to compare their singing pitch to the intended melody.

## Tech Stack

- **Language**: Swift (SwiftUI)
- **Platform**: iOS
- **Audio Framework**: AudioKit, AudioKitEX, SoundpipeAudioKit, AudioKitUI
- **MIDI**: AudioKit sequencer with UprightPianoKW soundfont
- **UI**: SwiftUI + UIViewRepresentable for canvas-based visualizations
- **Reactive**: Combine framework

## Project Structure

```
SingPractice/
├── SingPractice/
│   ├── Assets/                              # 오디오 에셋
│   │   ├── vocals.wav                       # 백킹 트랙
│   │   └── 사랑했잖아...-린.wav             # 메인 노래 파일
│   ├── Assets.xcassets/                     # 앱 아이콘, 컬러
│   ├── Models/
│   │   └── TunerData.swift                  # 데이터 모델 (TunerData, PitchPoint, TimePitchData)
│   ├── Audio/
│   │   └── AudioRecorderManager.swift       # 핵심 오디오 엔진 (마이크, 피치 감지, 재생, 믹싱)
│   ├── MIDI/
│   │   ├── MIDITrackViewModel.swift         # MIDI 시퀀서 제어 (MyMIDITrackViewModel)
│   │   └── MIDITrackView.swift              # MIDI 노트 타임라인 렌더링 (NoteView, NotesModel, MyMIDITrackView)
│   ├── Views/
│   │   ├── PitchVisualizerView.swift        # 메인 화면 (피치 구체, MIDI 트랙, 전체 레이아웃)
│   │   ├── TrailView.swift                  # Canvas 기반 피치 궤적 시각화
│   │   ├── PlaybackControls.swift           # 속도/피치 슬라이더 컨트롤
│   │   └── InfoPanel.swift                  # 주파수·음계·음량 정보 패널 + 입력 장치 선택
│   ├── ContentView.swift                    # 루트 뷰 래퍼 (AudioLevelView만 포함)
│   ├── SingPracticeApp.swift                # 앱 진입점
│   ├── Info.plist                           # 마이크 권한, 백그라운드 오디오
│   └── SingPractice.entitlements            # Inter-app audio 권한
├── SingPracticeTests/
└── SingPracticeUITests/
```

## Key Components

### Models (`Models/`)
| 타입 | 파일 | 설명 |
|---|---|---|
| `TunerData` | TunerData.swift | 피치·음량·음이름 데이터 |
| `PitchPoint` | TunerData.swift | 피치 궤적 포인트 (좌표, 타임스탬프, 투명도) |
| `TimePitchData` | TunerData.swift | 재생 속도·피치 시프트 값 |

### Audio (`Audio/`)
| 타입 | 파일 | 설명 |
|---|---|---|
| `AudioRecorderManager` | AudioRecorderManager.swift | 마이크 입력, 피치 감지(PitchTap), 오디오 재생, TimePitch, Mixer |

### MIDI (`MIDI/`)
| 타입 | 파일 | 설명 |
|---|---|---|
| `MyMIDITrackViewModel` | MIDITrackViewModel.swift | MIDI 시퀀서, 템포 추적, 재생/정지 |
| `NoteView` | MIDITrackView.swift | MIDI 노트 렌더링 UIView |
| `NotesModel` | MIDITrackView.swift | UIViewRepresentable MIDI 노트 타임라인 |
| `MyMIDITrackView` | MIDITrackView.swift | MIDI 트랙 SwiftUI 래퍼 |

### Views (`Views/`)
| 타입 | 파일 | 설명 |
|---|---|---|
| `PitchVisualizerView` | PitchVisualizerView.swift | 메인 화면 (피치 구체, MIDI 트랙, 레이아웃) |
| `TrailView` | TrailView.swift | Canvas 기반 피치 히스토리 궤적 (페이드아웃) |
| `PlaybackControls` | PlaybackControls.swift | 속도·피치 슬라이더 |
| `InfoPanel` | InfoPanel.swift | 주파수·음계·음량 표시 패널 |
| `InputDevicePicker` | InfoPanel.swift | 오디오 입력 장치 선택 메뉴 |

## Core Features

### 1. Real-time Pitch Detection
- 마이크 입력: AudioKit `PitchTap`
- 진폭 임계값 `0.1` 이하는 무음 처리
- 주파수 → 음이름 변환 (샵/플랫 표기 모두 지원)
- 피치 구체가 실시간으로 수직 이동

### 2. Backing Track Playback
- WAV 파일을 앱 번들에서 로드
- `TimePitch` 노드: 피치 시프트(±1200 센트) + 재생 속도(0.3125x–5.0x)
- 앱 실행 시 자동 재생
- 마이크 입력과 `Mixer`로 믹싱

### 3. MIDI Reference Track
- MIDI 파일: Cloudflare R2 CDN에서 원격 로드
- 수평 컬러 바 타임라인으로 렌더링
- 오디오 재생 위치와 동기화

### 4. Pitch History Trail
- 최근 ~3초 피치를 Canvas에 페이드아웃 궤적으로 표시
- 최대 150개 포인트 (링 버퍼)

### 5. Playback Controls
- 속도 슬라이더
- 피치 시프트 슬라이더
- 재생 / 일시정지 / 정지

## Audio Session Configuration

- Mode: `playAndRecord`
- Inter-app audio entitlement: enabled
- 백그라운드 오디오: enabled (`UIBackgroundModes: audio`)
- 마이크 권한: 필수 (Info.plist에 한국어 설명)

## Dependencies (Swift Package Manager)

- `AudioKit` — 핵심 오디오 처리
- `AudioKitEX` — 확장 DSP
- `SoundpipeAudioKit` — PitchTap, TimePitch
- `AudioKitUI` — 사전 제작 UI 컴포넌트

## Development Notes

- MIDI 파일 URL은 Cloudflare R2 엔드포인트에 하드코딩 — 변경 시 `MIDI/MIDITrackViewModel.swift`와 `Views/PitchVisualizerView.swift` 두 곳 업데이트 필요
- 오디오 파일은 번들 이름으로 로드 — `Assets/`에 파일이 있어야 하고 Xcode 타겟에 추가되어야 함
- WAV 형식 사용 (MP3는 AudioKit Mixer와 호환 문제로 변환)
- `Mixer` 노드가 오디오 플레이어 + 마이크 입력을 동시에 출력으로 라우팅

## Git Branches

- `main` — 안정 브랜치
- `new` — 개발 브랜치

## Common Tasks

### Build & Run
`SingPractice.xcodeproj`를 Xcode에서 열고 실제 iOS 기기에서 실행 (마이크 필요; 시뮬레이터는 오디오 지원 제한)

### Adding a New Song
1. WAV 파일을 `SingPractice/Assets/`에 추가
2. Xcode 타겟에 파일 추가 (Build Phases > Copy Bundle Resources)
3. `Audio/AudioRecorderManager.swift`의 `setupAudioPlayer()`에서 파일명 업데이트
4. MIDI 파일 업로드 후 `MIDI/MIDITrackViewModel.swift`의 URL 업데이트
5. `Views/PitchVisualizerView.swift`의 `midiurl` 상태값도 업데이트

### 새 기능 추가 시 주의사항
> **중요**: 새 기능을 추가하거나 파일 구조가 바뀌면 반드시 이 CLAUDE.md 파일을 최신화할 것
