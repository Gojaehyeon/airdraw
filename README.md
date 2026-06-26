# AirDraw

아이폰 카메라로 종이를 비추고, 그 위에 참조 이미지를 겹쳐 **트레이싱(따라 그리기)** 을 돕는 AR 앱.
ARKit 수평면 인식으로 이미지를 종이에 "붙여" 두기 때문에, 폰을 움직여도 그림이 종이에 고정된 것처럼 보입니다. (Da Vinci Eye / Camera Lucida 방식)

## 기능

- **이미지 불러오기 + 투명도 조절** — 사진 보관함에서 참조 이미지 선택, 슬라이더로 반투명도(5~100%) 조절
- **위치/크기/회전** — 한 손가락 드래그(이동), 핀치(크기), 두 손가락 회전
- **평면 인식 + 종이에 고정** — ARKit 월드 트래킹으로 종이를 인식, 탭하면 그 위에 이미지 앵커링
- **잠금 + 화면 꺼짐 방지** — 위치를 맞춘 뒤 잠그면 그리는 동안 안 움직이고, 화면도 안 꺼짐
- **필터** — 원본 / 흑백 / 외곽선(엣지) / 스케치 (Core Image)

## 요구 사항

- **실제 아이폰 필요** — ARKit은 시뮬레이터에서 동작하지 않습니다. World Tracking을 지원하는 기기(A9 이상, 대부분의 현행 아이폰).
- Xcode (이 머신에선 `/Applications/Xcode-beta.app`, Xcode 27)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) — `.xcodeproj` 생성용

## 빌드 & 실행

```bash
# 1) 프로젝트 파일 생성 (project.yml -> AirDraw.xcodeproj)
export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer
xcodegen generate

# 2) Xcode로 열기
open AirDraw.xcodeproj
```

Xcode에서:
1. 타깃 `AirDraw` 선택 → **Signing & Capabilities** 탭에서 본인 Apple ID 팀(Team) 지정 (무료 계정 가능)
2. 아이폰을 USB로 연결하고 빌드 대상으로 선택
3. ⌘R 로 실행 → 처음 실행 시 카메라/사진 권한 허용
4. 폰을 종이 위로 움직여 평면을 인식 → 종이를 탭해서 이미지 배치 → 투명도 낮추고 따라 그리기

> 무료 개발자 계정은 7일마다 재서명이 필요합니다. App Store 배포나 장기 사용엔 유료 개발자 프로그램($99/년)이 필요합니다.

## 구조

```
project.yml                  XcodeGen 프로젝트 정의
Resources/
  Info.plist                 카메라/사진 권한, ARKit required
  Assets.xcassets            앱 아이콘, 액센트 컬러
Sources/
  AirDrawApp.swift           앱 진입점
  ContentView.swift          루트 화면 + 안내 힌트
  ControlsView.swift         하단 컨트롤 패널 (이미지/투명도/필터/잠금)
  OverlayStore.swift         공유 상태 (ObservableObject)
  ImageProcessing.swift      Core Image 필터 (흑백/엣지/스케치)
  ARTracingView.swift        ARSCNView 래퍼 — 평면 검출, 앵커링, 제스처
```

## 사용 팁

- 폰을 종이에서 적당히(20~40cm) 띄우고, 거치대나 받침을 쓰면 양손으로 그리기 편합니다.
- 평면 인식이 잘 안 되면 종이에 패턴/글씨가 있는 면을 비추거나 조명을 밝게 하세요.
- 위치를 맞춘 뒤 **잠금**을 켜면 그리는 동안 손이 닿아도 이미지가 안 움직입니다.
