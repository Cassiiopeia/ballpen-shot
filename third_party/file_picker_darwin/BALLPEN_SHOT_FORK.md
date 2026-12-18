# file_picker_darwin 포크 (볼핀샷 #383, #472)

원본: file_picker_darwin 2.4.2 (pub.dev). 바꾼 곳은 `darwin/file_picker_darwin/Sources/file_picker_darwin/PickLoader.swift` 한 파일.
- 고른 영상을 동시에 모두 복사하지 않고 하나씩 차례로 복사 (56개 동시 복사 방지)
- 임시 폴더 볼륨 빈 공간이 1GB 아래면 남은 항목은 복사하지 않고 실패 처리
- 복사 실패 시 덜 복사된 임시 파일 삭제
upstream 2.4.2 와 달라진 줄은 "볼핀샷 보정(#383)" 주석으로 표시. 새 버전으로 올릴 때 같은 3가지를 다시 적용하거나 upstream 반영 여부 확인.
- (#472) 메서드 `cancelPickCopy`: 복사 중인 선택의 남은 항목을 복사하지 않고 건너뜀 (PickLoader.swift 의 PickCopyCancellation, IOSFilePickerHandler.swift)
