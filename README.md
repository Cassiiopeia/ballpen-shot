# 볼핀샷 · BallPinShot

골프 스윙 영상에 공의 비행 궤적을 그려 보는 Flutter 앱입니다.

[브라우저에서 열기](https://cassiiopeia.github.io/ballpen-shot/)

## 사용법

1. 기기에서 스윙 영상을 엽니다.
2. 영상을 멈추고 공의 위치를 찍습니다. 재생 위치를 조금씩 옮기며 여러 점을 추가합니다.
3. 볼펜, 형광펜, 네온펜을 고르고 색과 굵기를 조절합니다.
4. 재생해서 시간에 따라 그려지는 궤적을 확인합니다.

영상은 기기에서 처리합니다. 현재 버전은 수동으로 궤적을 작성하며 편집 내용을 세션 동안 유지합니다.

## 실행

```sh
flutter pub get
flutter run -d chrome
```

연결된 iOS 15 이상 또는 Android 기기에서는 `flutter devices`로 ID를 확인한 뒤 `flutter run -d <ID>`를 실행합니다.

<!-- AUTO-VERSION-SECTION: DO NOT EDIT MANUALLY -->
## 최신 버전 : v0.15.0 (2026-12-02)

[전체 버전 기록 보기](CHANGELOG.md)
