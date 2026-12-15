<div align="center">

<img src="docs/images/icon.png" alt="볼핀샷 아이콘" width="96">

# 볼핀샷 · BallPinShot

**스윙 영상 위에 공이 날아간 길을 기기 안에서 그립니다.**

휴대전화로 찍은 영상에서 타구 모양을 보고 공유하고 싶은 골퍼를 위한 앱입니다.

[English](README.md) | **한국어**

[![App Store](https://img.shields.io/itunes/v/6841714689?label=App%20Store)](https://apps.apple.com/kr/app/id6841714689) [![CI](https://github.com/Cassiiopeia/ballpen-shot/actions/workflows/PROJECT-FLUTTER-CI.yaml/badge.svg?branch=main)](https://github.com/Cassiiopeia/ballpen-shot/actions/workflows/PROJECT-FLUTTER-CI.yaml) [![Release](https://img.shields.io/github/v/release/Cassiiopeia/ballpen-shot?label=release)](https://github.com/Cassiiopeia/ballpen-shot/releases/latest) [![Site](https://img.shields.io/badge/site-live-4f46e5)](https://cassiiopeia.github.io/ballpen-shot/?lang=ko)

<img src="docs/images/editor.jpg" alt="스윙 영상 위 빨간 궤적" width="240"> <img src="docs/images/color.jpg" alt="궤적 색 바꾸기" width="240"> <img src="docs/images/library.jpg" alt="저장한 샷 보관함" width="240">

</div>

## 받기

| 어디서 | 방법 |
|---|---|
| iPhone (iOS 16 이상) | [App Store 무료](https://apps.apple.com/kr/app/id6841714689) |
| 브라우저 | [웹 편집기](https://cassiiopeia.github.io/ballpen-shot/app/) (직접 그리기만, 편집 내용은 세션 동안 유지) |
| Android | Google Play 비공개 테스트 중, 공개 전. 아래 방법으로 소스에서 빌드 |

## 기능

| 기능 | 하는 일 | iOS / Android | 웹 |
|---|---|:---:|:---:|
| 자동 분석 | 타구를 찾아 궤적 생성, 여러 영상 차례 분석 | ✅ | ❌ |
| 직접 그리기 | 확대경으로 점 찍고 끌기, 착지 위치 수정, 되돌리기 | ✅ | ✅ |
| 선 꾸미기 | 프리셋, 색상, 효과, 타깃 표식, 스코어 표시 | ✅ | ✅ |
| 영상 저장 | 원본·1080p·720p, 원속·0.5배, 저장 또는 공유 | ✅ | ❌ |
| 보관함 | 날짜별 모음, 즐겨찾기 | ✅ | ❌ |

분석과 편집은 기기 안에서 하고 회원 가입이 없습니다. [개인정보처리방침](https://cassiiopeia.github.io/ballpen-shot/privacy.html)

## 맞지 않는 경우

영상의 화질, 배경, 촬영 각도에 따라 자동 분석이 타구를 찾지 못할 수 있습니다. 이때는 직접 점을 찍어 그리세요.

## 소스에서 빌드

로컬 빌드는 기여 준비·테스트 목적에만 허용됩니다 ([라이선스](#라이선스) 참고).


```bash
flutter pub get
flutter run            # 연결된 iOS 16 이상 또는 Android 기기
flutter run -d chrome  # 웹 편집기
```

점검은 `flutter analyze`, `flutter test`. 코드 규칙 [CONVENTIONS.md](docs/architecture/CONVENTIONS.md), 용어 [glossary](docs/glossary.md), 문의와 버그는 [Issues](https://github.com/Cassiiopeia/ballpen-shot/issues).

[전체 버전 기록](CHANGELOG.md) · [최신 릴리스](https://github.com/Cassiiopeia/ballpen-shot/releases/latest)

## 라이선스

볼핀샷은 오픈소스가 아닌 독점(상용) 소프트웨어입니다. 저작권 (c) 2026 SUH SAECHAN, 모든 권리 보유. 코드 열람, GitHub 약관에 따른 fork, 기여 준비용 로컬 빌드는 허락 없이 할 수 있고, 그 밖의 사용은 서면 허락이 필요합니다. [LICENSE](LICENSE), [CONTRIBUTING.md](CONTRIBUTING.md) 참고. 제3자 패키지·폰트·소리는 각자의 라이선스를 따릅니다.
