# 볼펜샷 2단계 설계: 샷 보관함과 저장, 기본 스타일 지정

이슈: https://github.com/Cassiiopeia/ballpen-shot/issues/5
앞 단계: [1단계 설계](2026-12-02-editor-redesign-stage1-design.md)

## 의도

편집한 샷이 앱을 닫아도 남고, 다시 열어 이어서 고칠 수 있어야 한다.
홈은 저장한 샷을 한눈에 보는 보관함이 되고, 각 칸만 봐도 어떤 샷인지(첫 장면 + 궤적) 알 수 있어야 한다.

## 목표

- 편집기 "완료" > 샷 저장(영상 사본, 점, 스타일, 좌우 반전, 만든 시각) > 보관함 복귀. 점 0개도 저장
- 보관함: 3열 격자, 날짜 묶음 머리글, 전체/즐겨찾기 거르기, 여러 개 선택 삭제
- 샷 다시 열기 > 이어서 편집 > "완료" 시 같은 샷 갱신
- 즐겨찾기(편집기 별 버튼, 격자 칸 별 표시)
- 기본 스타일 지정 > 새 영상은 그 스타일로 시작
- 웹: 저장 없이 한 번 쓰는 편집 그대로 (완료·별·기본값·보관함 숨김)

## 하지 않는 것 (이번 단계)

영상 내보내기, 샷 이름·메모, 정렬 바꾸기, 검색, 클라우드 동기화, 색인에 없는 고아 파일 청소, 웹 저장(IndexedDB), 라이트 테마.

## 접근

1. **JSON 색인 파일 하나 + 영상·미리보기 파일** (선택): 패키지 추가가 `path_provider`와 미리보기 추출뿐, 샷 수백 개 규모에서 통째로 읽고 쓰기 충분, 임시 파일 > rename으로 손상 방지, 테스트는 임시 폴더로 가능
2. SQLite(drift/sqflite): 질의·부분 갱신에 유리하지만 지금 필요 없는 코드 생성·네이티브 의존성이 늘어 제외
3. 샷마다 JSON 파일: 색인 손상 범위는 줄지만 목록을 읽을 때 파일을 전부 열어야 하고 기본 스타일을 둘 곳이 따로 필요해 제외

편집기 초기 상태 주입: 루트 `editorSessionProvider`에 세션을 넣고 `EditorNotifier.build`가 읽음 (중첩 `ProviderScope` 재정의보다 단순, 기존 `ProviderContainer()` 테스트 그대로 통과).

## 패키지

- `path_provider`: 앱 문서 폴더 경로
- `fc_native_video_thumbnail` 2.2.0: 미리보기 추출. iOS·Android 지원, 2026년에도 릴리스가 이어짐(3.x 이상은 Flutter 3.44 요구라 3.38에서는 2.2.0으로 해석), OS 기본 API만 써서 추가 네이티브 의존성 없음. `video_thumbnail`은 Dart 3 미지원 선언(sdk <3.0.0)과 낡은 Android 빌드 설정, `get_thumbnail_video`는 2024년 이후 갱신 없음

## 폴더 구조

```
lib/features/library/
  domain/
    shot.dart                    Shot
    shot_content.dart            ShotContent (편집 내용: 점, 스타일, 프리셋, 좌우 반전)
    shot_library_index.dart      ShotLibraryIndex (색인: 스키마 버전, 샷 목록, 기본 스타일)
    shot_date_group.dart         ShotDateGroup, ShotFilter
  application/
    shot_repository.dart         ShotRepository (abstract)
    file_shot_repository.dart    파일 구현
    memory_shot_repository.dart  메모리 구현 (테스트·웹)
    shot_index_file.dart         색인 파일 읽기·교체 쓰기
    shot_thumbnail_extractor.dart        미리보기 추출 계약
    native_shot_thumbnail_extractor.dart 플러그인 구현
    shot_library_service.dart    정렬, 거르기, 날짜 묶음, 머리글 문구
    shot_library_state.dart      ShotLibraryState
    shot_library_notifier.dart   ShotLibraryNotifier + provider
  presentation/widgets/
    shot_library_view.dart       보관함 본문 (머리 줄, 칩, 격자, 선택 모드)
    shot_library_header.dart shot_date_group_header.dart shot_grid_tile.dart shot_tile_preview.dart
lib/features/editor/application/editor_session.dart   EditorSession + editorSessionProvider
lib/features/editor/presentation/widgets/ editor_favorite_button.dart editor_default_style_button.dart
lib/features/home/presentation/widgets/ home_start_view.dart home_pick_video_action.dart
lib/presentation/design/components/ bs_filter_chip.dart bs_selection_mark.dart
```

의존 방향: `home` > `library`, `editor` / `editor` > `library`(application, domain) / `library`는 `editor`·`home`을 모름.
`library/domain`은 `dart:ui`, `flutter/foundation`, `trajectory/domain`만 사용. 화면은 `ShotLibraryNotifier`만 부르고 저장소를 직접 부르지 않음.

## 주요 타입 계약

```dart
// domain
@immutable class ShotContent { points, style, selectedPresetId, isMirrored;
  bool hasSameEditAs(ShotContent other);        // 점·스타일·좌우 반전 비교
  toJson() / ShotContent.fromJson(map) }
@immutable class Shot { id, videoRelativePath, thumbnailRelativePath?, videoAspectRatio,
  content, isFavorite, createdAt, updatedAt; copyWith; toJson / fromJson(실패 시 null) }
@immutable class ShotLibraryIndex { static const currentSchemaVersion = 1; shots, defaultStyle?;
  withShotAdded / withShotReplaced / withoutShots / withDefaultStyle; toJson / fromJson }
TrajectoryPoint.toJson/fromJson, TrajectoryStyle.toJson/fromJson   // trajectory/domain에 추가

// application
abstract class ShotRepository {
  String? get storageRootPath;                  // 상대 경로 기준 폴더, 파일이 없는 저장소는 null
  Future<ShotLibraryIndex> loadIndex();
  Future<ShotLibraryIndex> createShot({required String sourceVideoPath, required double videoAspectRatio, required ShotContent content});
  Future<ShotLibraryIndex> updateShotContent(String shotId, ShotContent content);
  Future<ShotLibraryIndex> setFavorite(String shotId, {required bool isFavorite});
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds);
  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style);
}
final shotRepositoryProvider;                    // 웹 MemoryShotRepository, 그 외 FileShotRepository
final isShotLibrarySupportedProvider;            // !kIsWeb
final shotLibraryProvider = AsyncNotifierProvider<ShotLibraryNotifier, ShotLibraryState>;
class ShotLibraryNotifier { saveShot({shotId, sourceVideoPath, videoAspectRatio, content}),
  toggleFavorite(shotId), deleteShots(ids), saveDefaultStyle(style) }

// editor (기존 API 유지 + 추가)
@immutable class EditorSession { shotId?, sourceVideoPath?, content;
  EditorSession.newVideo({sourceVideoPath, defaultStyle}); EditorSession.savedShot(Shot) }
final editorSessionProvider;                     // EditorSessionNotifier.open(session)
EditorState: + savedContent, currentContent, hasUnsavedChanges
EditorScreenLayout / EditorTopBar: + onDonePressed(null이면 완료·별·기본값 숨김), isSavingShot
SwingVideoPickResult.opened(controller, {sourceVideoPath}), SwingVideoPicker.openSavedVideo(path)
TrajectoryPainter.thumbnail({curve, style})      // 격자 칸용: 전체 경로, 정적
BsPillButton: + isCompact, isDestructive / BsIconButton: + isSelected
```

## 저장 형식

```
<앱 문서 폴더>/shots/
  index.json          색인 (index.json.tmp에 쓰고 rename으로 교체)
  <id>.<확장자>       영상 사본
  <id>.jpg            미리보기 (추출 실패 시 없음)
```

```json
{ "schemaVersion": 1,
  "defaultStyle": { "color": 4281297919, "thickness": 3, "texture": "solid", ... },
  "shots": [ { "id": "shot_1764650000000000_3fa9", "videoPath": "shots/<id>.mp4",
      "thumbnailPath": "shots/<id>.jpg", "videoAspectRatio": 0.5625,
      "points": [ { "timeMicroseconds": 120000, "x": 0.31, "y": 0.72 } ],
      "style": { ... }, "selectedPresetId": "ballpen", "isMirrored": false,
      "isFavorite": false, "createdAt": "2026-12-02T10:00:00.000", "updatedAt": "..." } ] }
```

- 경로는 문서 폴더 기준 상대 경로 (iOS 컨테이너 경로 변경 대응)
- 읽기 내성: 모르는 enum 이름·빠진 필드는 기본값, 필수값(id, videoPath)이 없는 샷은 건너뜀, 색인 전체가 깨졌으면 `index.json.corrupt`로 옮기고 빈 보관함으로 시작
- 만들기 순서: 영상 복사 > 미리보기 추출(실패 허용) > 색인 교체. 색인 쓰기 실패 시 복사한 파일 삭제
- 삭제 순서: 색인 교체 > 영상·미리보기 파일 삭제
- 쓰기 작업은 한 줄로 세워 순서대로 실행

## 화면 흐름

- `HomePage`: 웹이거나 샷 0개 > 기존 시작 화면 / 샷 있음 > `ShotLibraryView` + 아래 떠 있는 "영상 고르기"(하단 여백 = 시작 화면 버튼)
- 보관함: 머리 줄("보관함", "선택") > 칩 "전체 / 즐겨찾기" > 날짜 묶음("12월 2일 (수)" + 개수)별 3열 격자(sliver)
  - 칸: 미리보기(작게 디코드) 위 `TrajectoryPainter.thumbnail`, 좌우 반전 반영, 즐겨찾기 별, 등장 페이드, `RepaintBoundary`. 미리보기가 없으면 어두운 바탕 위 궤적
  - 선택 모드: 머리 줄이 "N개 선택 / 취소"로, 아래 버튼이 "삭제"로 전환. 칸마다 선택 표시. 삭제는 `showBsConfirmDialog` 확인 후
- 칸 탭 > 저장된 영상 열기 > `EditorSession.savedShot` > `EditorPage`
- 영상 고르기 > `EditorSession.newVideo(기본 스타일)` > `EditorPage`
- 편집기 위 줄: 닫기, 별(저장된 샷만) | (확대 시) 원래 크기, 되돌리기, 다시 실행, "완료"
  - 그 아래 가운데 알약: "기본값으로 사용" / 이미 기본값이면 체크 + "기본값" (위 줄 한 줄에는 375 폭에서 자리가 모자라 둘째 줄에 둠)
  - 닫기: `hasUnsavedChanges`면 확인 대화상자, 아니면 바로 닫힘
  - 완료: 저장 중 진행 표시, 실패 시 다시 시도 확인

## 테스트

- 직렬화: 점·스타일·샷·색인 왕복, 모르는 enum·빠진 필드·깨진 항목 내성
- 파일 저장소(임시 폴더): 만들기·갱신·즐겨찾기·삭제(파일까지), 다시 읽기, 임시 파일 잔여·깨진 색인 내성, 미리보기 실패 허용
- `ShotLibraryNotifier`, `ShotLibraryService`(정렬, 거르기, 날짜 묶음, 머리글)
- 보관함 화면: 빈 상태(시작 화면), 격자, 날짜 묶음, 즐겨찾기 거르기, 선택 삭제, 375x667 / 390x844 / 430x932 넘침 없음
- 편집기: 세션 주입, 변경 여부, 완료 > 다시 열기 > 갱신 흐름(메모리 저장소), 위 줄 버튼 노출과 넘침
- 규칙 테스트: `domain`은 `dart:io`·플러그인 금지, `presentation`은 저장소·플러그인 직접 import 금지, `library`는 `editor`·`home` import 금지
