import 'dart:convert';
import 'dart:ui';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_export_engine.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'shot_test_factory.dart';

/// 파일에 쓰고 읽은 것과 같은 형태로 변환 (JSON 문자열 왕복)
Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  final DateTime createdAt = DateTime(2026, 12, 2, 10);
  final DateTime completedAt = DateTime(2026, 12, 2, 10, 5);
  final BallFlight flight = BallFlight(
    points: testTrajectoryPoints,
    impactTime: const Duration(seconds: 2),
  );

  BallFlight createFlight(int impactSeconds) => BallFlight(
    impactTime: Duration(seconds: impactSeconds),
    points: <TrajectoryPoint>[
      TrajectoryPoint(
        time: Duration(seconds: impactSeconds),
        position: const Offset(0.5, 0.8),
      ),
      TrajectoryPoint(
        time: Duration(seconds: impactSeconds + 1),
        position: const Offset(0.5, 0.4),
      ),
    ],
  );

  testRows('저장 왕복 표: 점·스타일·샷·타구 여러 개·색인·분석 기록', <String, void Function()>{
    '관측 경로 타구는 왕복해도 점을 매끄럽게 지나는 선 유지, 이전 형식은 꺼짐': () {
      final BallFlight observedFlight = BallFlight(
        points: testTrajectoryPoints,
        impactTime: const Duration(seconds: 2),
        isObservedTrack: true,
      );
      final BallFlight? restored = BallFlight.fromJson(
        _roundTripJson(observedFlight.toJson()),
      );
      expect(restored, observedFlight);
      expect(restored!.isObservedTrack, isTrue);
      expect(
        BallFlight.fromJson(_roundTripJson(flight.toJson()))!.isObservedTrack,
        isFalse,
      );
    },
    '가상 구간·숨김 시각(#177)·외삽 꼬리·옮긴 착지(#249) 왕복, 키 없는 이전 저장본은 기본값': () {
      final BallFlight bridgedFlight = BallFlight(
        points: testTrajectoryPoints,
        impactTime: const Duration(seconds: 2),
        isObservedTrack: true,
        virtualSpans: const <TrajectoryVirtualSpan>[
          TrajectoryVirtualSpan(
            start: Duration(milliseconds: 2200),
            end: Duration(milliseconds: 3800),
          ),
        ],
        visibleUntil: const Duration(milliseconds: 4500),
        extrapolatedTail: const TrajectoryExtrapolatedTail(
          start: Duration(milliseconds: 3800),
          isLandingReached: true,
          isLandingMoved: true,
        ),
      );
      expect(
        BallFlight.fromJson(_roundTripJson(bridgedFlight.toJson())),
        bridgedFlight,
      );
      // 옮긴 착지 키 없는 이전 저장본 꼬리 > 옮기지 않은 착지
      final Map<String, Object?> legacyTailJson = bridgedFlight.toJson();
      legacyTailJson['extrapolatedTail'] = <String, Object?>{
        'extrapolatedFromMicroseconds': 3800000,
        'isLandingReached': true,
      };
      expect(
        BallFlight.fromJson(_roundTripJson(legacyTailJson))!.extrapolatedTail,
        const TrajectoryExtrapolatedTail(
          start: Duration(milliseconds: 3800),
          isLandingReached: true,
        ),
      );
      // 예측 삭제 표시(#371) 왕복, 키 없는 이전 저장본은 false
      final BallFlight predictionRemoved = BallFlight(
        points: testTrajectoryPoints,
        extrapolatedTail: const TrajectoryExtrapolatedTail(
          start: Duration(milliseconds: 3800),
          isLandingReached: false,
          isPredictionRemoved: true,
        ),
      );
      expect(
        BallFlight.fromJson(_roundTripJson(predictionRemoved.toJson())),
        predictionRemoved,
      );
      expect(bridgedFlight.isPredictionRemoved, isFalse);
      final BallFlight legacy = BallFlight.fromJson(
        _roundTripJson(flight.toJson()),
      )!;
      expect(legacy.virtualSpans, isEmpty);
      expect(legacy.visibleUntil, isNull);
      expect(legacy.extrapolatedTail, isNull);
      expect(flight.toJson().containsKey('virtualSpans'), isFalse);
    },
    '표식 설정·타깃 자리·거리 왕복(#315), 키 없는 이전 저장본·깨진 값은 꺼짐': () {
      final ShotContent markedContent = ShotContent(
        flights: <BallFlight>[
          flight.withRecord(
            targetPosition: () => const Offset(0.62, 0.71),
            targetDistance: () =>
                const FlightDistance(distance: 150, unit: DistanceUnit.yard),
          ),
        ],
        style: TrajectoryStyle.fallback,
        overlay: const ShotOverlay(
          markers: ShotMarkerSettings(
            isTeeVisible: true,
            targetShape: TargetMarkerShape.flag,
            targetLabel: TargetMarkerLabel.distance,
            targetLabelStyle: TargetLabelStyle.plain,
            sizePercent: 125,
          ),
        ),
      );
      expect(
        ShotContent.fromJson(
          _roundTripJson(markedContent.toJson())! as Map<Object?, Object?>,
        ).hasSameEditAs(markedContent),
        isTrue,
      );
      // 키 없는 이전 저장본 > 표식 꺼짐, 타깃 자리·거리 없음
      final ShotContent legacy = ShotContent.fromJson(
        _roundTripJson(
              ShotContent(
                flights: <BallFlight>[flight],
                style: TrajectoryStyle.fallback,
              ).toJson(),
            )!
            as Map<Object?, Object?>,
      );
      expect(legacy.overlay, ShotOverlay.none);
      expect(legacy.flights.single.targetPosition, isNull);
      expect(legacy.flights.single.targetDistance, isNull);
      // 모르는 모양·범위 밖 크기·깨진 거리 > 기본값
      expect(
        ShotMarkerSettings.fromJson(<String, Object?>{
          'targetShape': 'trophy',
          'markerSizePercent': 900,
        }),
        ShotMarkerSettings.hidden,
      );
      expect(
        FlightDistance.fromJson(<String, Object?>{
          'value': -3,
          'unit': 'meter',
        }),
        isNull,
      );
    },
    '비거리·비행 시간 켬 왕복(#321), 키 없는 이전 저장본·깨진 값은 표시 없음': () {
      final ShotContent numberedContent = ShotContent(
        flights: <BallFlight>[
          flight.withRecord(
            carryDistance: () =>
                const FlightDistance(distance: 231, unit: DistanceUnit.meter),
          ),
        ],
        style: TrajectoryStyle.fallback,
        overlay: const ShotOverlay(
          numbers: ShotNumberSettings(isFlightTimeVisible: true),
        ),
      );
      expect(
        ShotContent.fromJson(
          _roundTripJson(numberedContent.toJson())! as Map<Object?, Object?>,
        ).hasSameEditAs(numberedContent),
        isTrue,
      );
      expect(
        BallFlight.fromJson(_roundTripJson(flight.toJson()))!.carryDistance,
        isNull,
      );
      expect(
        ShotOverlay.fromJson(<String, Object?>{'numbers': 'on'}),
        ShotOverlay.none,
      );
    },
    '자르기 구간 왕복(#415), 키 없는 이전 저장본은 전체, 최소 길이 미만·깨진 값은 전체, 경계 보정과 제안 구간': () {
      const Duration videoDuration = Duration(seconds: 20);
      final ShotTrimRange trim = ShotTrimRange.clamped(
        start: const Duration(seconds: 3),
        end: const Duration(seconds: 9),
        videoDuration: videoDuration,
      )!;
      final ShotContent trimmedContent = ShotContent(
        style: TrajectoryStyle.fallback,
        trim: trim,
      );
      final ShotContent restored = ShotContent.fromJson(
        _roundTripJson(trimmedContent.toJson())! as Map<Object?, Object?>,
      );
      expect(restored.trim, trim);
      // 소리 끄기: 켠 샷만 키를 남기고, 키 없는 이전 저장본은 소리 있음
      final ShotContent mutedContent = ShotContent(
        style: TrajectoryStyle.fallback,
        clipEdit: const ShotClipEdit(isSoundMuted: true),
      );
      expect(
        ShotContent.fromJson(
          _roundTripJson(mutedContent.toJson())! as Map<Object?, Object?>,
        ).clipEdit,
        mutedContent.clipEdit,
      );
      expect(trimmedContent.toJson().containsKey('clipEdit'), isFalse);
      expect(mutedContent.hasSameEditAs(trimmedContent), isFalse);
      // 화면 비율: 키 왕복, 세로 영상 1:1 은 공 출발점을 안에 두고 픽셀은 짝수
      const ShotClipEdit framed = ShotClipEdit(
        aspectRatio: ShotAspectRatio.square,
        frameCenter: Offset(0.5, 0.75),
      );
      expect(ShotClipEdit.fromJson(_roundTripJson(framed.toJson())), framed);
      final ShotFrameArea frame = ShotFrame.of(
        flights: <BallFlight>[
          BallFlight(
            points: const <TrajectoryPoint>[
              TrajectoryPoint(time: Duration.zero, position: Offset(0.3, 0.9)),
              TrajectoryPoint(
                time: Duration(seconds: 2),
                position: Offset(0.7, 0.05),
              ),
            ],
          ),
        ],
        aspectRatio: ShotAspectRatio.square,
        chosenCenter: null,
        videoAspectRatio: 9 / 16,
        isMirrored: false,
      );
      expect(frame.area.contains(const Offset(0.3, 0.9)), isTrue);
      expect(frame.isLineCut, isTrue);
      expect(
        ProVideoEditorExportEngine.toCropPixels(
          frame.area,
          videoSize: const Size(1080, 1920),
          isMirrored: false,
          platform: TargetPlatform.iOS,
        ).size,
        const Size(1080, 1080),
      );
      expect(restored.hasSameEditAs(trimmedContent), isTrue);
      expect(
        ShotContent.fromJson(<String, Object?>{}).trim,
        isNull,
        reason: '키 없는 이전 저장본은 전체',
      );
      expect(
        ShotTrimRange.fromJson(<String, Object?>{'trimStartMicroseconds': 0}),
        isNull,
      );
      expect(
        ShotTrimRange.fromJson(<String, Object?>{
          'trimStartMicroseconds': 1000000,
          'trimEndMicroseconds': 1200000,
        }),
        isNull,
        reason: '최소 길이(1초) 미만',
      );
      // 전체와 같으면 null, 끝 손잡이는 시작에서 최소 길이 아래로 못 옮김
      expect(
        ShotTrimRange.clamped(
          start: Duration.zero,
          end: videoDuration,
          videoDuration: videoDuration,
        ),
        isNull,
      );
      expect(
        ShotTrimRange.withDraggedEdge(
          trim,
          isStartDragged: false,
          time: const Duration(seconds: 3),
          videoDuration: videoDuration,
        )!.duration,
        ShotTrimRange.minimumDuration,
      );
      // 제안: 임팩트 2초 전 ~ 착지 2초 뒤, 타구가 없으면 없음, 거의 전체면 없음
      final BallFlight flight = BallFlight(
        impactTime: const Duration(seconds: 8),
        points: <TrajectoryPoint>[
          TrajectoryPoint(
            time: const Duration(seconds: 8),
            position: const Offset(0.2, 0.8),
          ),
          TrajectoryPoint(
            time: const Duration(seconds: 11),
            position: const Offset(0.8, 0.9),
          ),
        ],
      );
      final ShotTrimRange suggestion = ShotTrimRange.suggestedFor(<BallFlight>[
        flight,
      ], videoDuration: videoDuration)!;
      expect(suggestion.start, const Duration(seconds: 6));
      expect(suggestion.end, const Duration(seconds: 13));
      expect(
        ShotTrimRange.suggestedFor(
          <BallFlight>[],
          videoDuration: videoDuration,
        ),
        isNull,
      );
      expect(
        ShotTrimRange.suggestedFor(<BallFlight>[
          BallFlight(
            impactTime: const Duration(seconds: 2),
            points: <TrajectoryPoint>[
              TrajectoryPoint(
                time: const Duration(seconds: 2),
                position: const Offset(0.2, 0.8),
              ),
              TrajectoryPoint(
                time: const Duration(seconds: 9),
                position: const Offset(0.8, 0.9),
              ),
            ],
          ),
        ], videoDuration: const Duration(seconds: 11)),
        isNull,
        reason: '줄어드는 길이가 최소 길이 미만이면 제안 없음',
      );
      expect(trim.countCutFlights(<BallFlight>[flight]), 1);
      expect(suggestion.countCutFlights(<BallFlight>[flight]), 0);
    },
    '저장된 자동 구간은 지금 타구에서 다시 계산(#819), 직접 정한 구간은 그대로': () {
      const Duration videoDuration = Duration(seconds: 20);
      BallFlight flight(int impactSeconds, int landingSeconds) => BallFlight(
        impactTime: Duration(seconds: impactSeconds),
        points: <TrajectoryPoint>[
          TrajectoryPoint(
            time: Duration(seconds: impactSeconds),
            position: const Offset(0.2, 0.8),
          ),
          TrajectoryPoint(
            time: Duration(seconds: landingSeconds),
            position: const Offset(0.8, 0.9),
          ),
        ],
      );
      ShotTrimRange autoRangeOf(BallFlight target) =>
          ShotTrimRange.suggestedFor(<BallFlight>[
            target,
          ], videoDuration: videoDuration)!;
      final ShotTrimRange staleRange = autoRangeOf(flight(3, 5));
      ShotContent contentOf(List<BallFlight> flights, {bool isAuto = true}) =>
          ShotContent(
            flights: flights,
            style: TrajectoryStyle.fallback,
            trim: staleRange,
            isTrimAuto: isAuto,
          );

      // 저장 구간(3~5초 타구, 1~7초)에 걸친 타구를 따라감: 표 (저장 구간의 타구들 > 남는 구간)
      final Map<String, (List<BallFlight>, ShotTrimRange?)> ownerRows =
          <String, (List<BallFlight>, ShotTrimRange?)>{
            '둘째 타구를 골라 저장': (
              <BallFlight>[flight(12, 14), flight(3, 5)],
              staleRange,
            ),
            '분석 뒤 착지가 길어짐': (
              <BallFlight>[flight(3, 8)],
              autoRangeOf(flight(3, 8)),
            ),
            '앞 타구가 더 길게 걸쳐도 구간의 주인 유지': (
              <BallFlight>[flight(1, 2), flight(3, 5)],
              staleRange,
            ),
            '둘이 걸치면 자동 구간이 더 겹치는 타구': (
              <BallFlight>[flight(6, 9), flight(4, 5)],
              autoRangeOf(flight(4, 5)),
            ),
            '겹침이 같으면 앞 타구': (
              <BallFlight>[flight(2, 5), flight(3, 6)],
              autoRangeOf(flight(2, 5)),
            ),
            '앞 타구의 구간이 저장 구간을 덮어도 같은 구간의 타구': (
              <BallFlight>[flight(2, 6), flight(3, 5)],
              staleRange,
            ),
            '걸친 타구 없음 > 전체': (<BallFlight>[flight(12, 14)], null),
          };
      ownerRows.forEach((String name, (List<BallFlight>, ShotTrimRange?) row) {
        final ShotContent resolved = contentOf(
          row.$1,
        ).withResolvedTrim(videoDuration);
        expect(resolved.trim, row.$2, reason: name);
        expect(resolved.isTrimAuto, isTrue, reason: name);
      });

      // 영상 길이 정보가 달라도 끝에 붙은 타구를 유지
      final ShotContent late = ShotContent(
        flights: <BallFlight>[flight(3, 5), flight(17, 19)],
        style: TrajectoryStyle.fallback,
        trim: autoRangeOf(flight(17, 19)),
        isTrimAuto: true,
      ).withResolvedTrim(videoDuration + const Duration(milliseconds: 400));
      expect(late.trim!.countCutFlights(<BallFlight>[flight(17, 19)]), 0);

      // 자동 구간을 만들 수 없음 > 자동인 채 전체, 저장 왕복에도 유지
      final ShotContent full = contentOf(<BallFlight>[
        flight(1, 19),
      ]).withResolvedTrim(videoDuration);
      expect(full.trim, isNull);
      expect(full.isTrimAuto, isTrue);
      final ShotContent reopened = ShotContent.fromJson(
        _roundTripJson(full.toJson())! as Map<Object?, Object?>,
      );
      expect(reopened.isTrimAuto, isTrue);
      expect(reopened.withResolvedTrim(videoDuration).trim, isNull);

      // 타구가 없음 > 자동 끔
      expect(
        contentOf(<BallFlight>[]).withResolvedTrim(videoDuration).isTrimAuto,
        isFalse,
      );

      // 직접 정한 구간은 그대로
      final ShotContent manual = contentOf(<BallFlight>[
        flight(12, 14),
      ], isAuto: false).withResolvedTrim(videoDuration);
      expect(manual.trim, staleRange);

      // 편집 화면은 플레이어 길이 뒤 화면 길이로 두 번 맞춤 (#1133)
      final Duration shorter = videoDuration - const Duration(milliseconds: 40);
      expect(manual.withResolvedTrim(shorter).trim, staleRange);
      final ShotContent overrun = manual.withResolvedTrim(
        staleRange.end - const Duration(seconds: 1),
      );
      expect(overrun.trim!.start, staleRange.start);
      expect(overrun.trim!.end, staleRange.end - const Duration(seconds: 1));
      expect(overrun.isTrimAuto, isFalse);
      final ShotContent auto = contentOf(<BallFlight>[
        flight(12, 14),
      ]).withResolvedTrim(videoDuration);
      expect(auto.withResolvedTrim(shorter).trim, auto.trim);
    },
    '분석 뒤 자동 자르기(#1017): 첫 타구 ~ 마지막 타구, 직접 정한 샷은 그대로, 왕복·타구 추가에도 전체 타구': () {
      const Duration videoDuration = Duration(seconds: 30);
      BallFlight flight(int impactSeconds) => BallFlight(
        impactTime: Duration(seconds: impactSeconds),
        points: <TrajectoryPoint>[
          TrajectoryPoint(
            time: Duration(seconds: impactSeconds),
            position: const Offset(0.2, 0.8),
          ),
          TrajectoryPoint(
            time: Duration(seconds: impactSeconds + 3),
            position: const Offset(0.8, 0.9),
          ),
        ],
      );
      final ShotContent applied = ShotContent(
        flights: <BallFlight>[flight(5), flight(12)],
        style: TrajectoryStyle.fallback,
      ).withAutoTrim(videoDuration);
      expect(applied.isTrimAuto, isTrue);
      expect(applied.trim!.start, const Duration(seconds: 3));
      expect(applied.trim!.end, const Duration(seconds: 17));

      final ShotContent reopened = ShotContent.fromJson(
        _roundTripJson(applied.toJson())! as Map<Object?, Object?>,
      );
      expect(reopened.trim, applied.trim);
      final ShotContent added = reopened
          .copyWith(flights: <BallFlight>[flight(5), flight(12), flight(20)])
          .withResolvedTrim(videoDuration);
      expect(added.trim!.end, const Duration(seconds: 25));

      // 사용자가 전체로 되돌린 내용은 다시 자르지 않음
      final ShotContent full = ShotContent(
        flights: <BallFlight>[flight(5)],
        style: TrajectoryStyle.fallback,
        isTrimChosenByUser: true,
      );
      expect(full.withAutoTrim(videoDuration).trim, isNull);
    },
    '스코어 표시 왕복(#322), 키 없는 이전 저장본은 없음, 모르는 모양·범위 밖 값은 기본': () {
      final ShotContent scoredContent = ShotContent(
        style: TrajectoryStyle.fallback,
        overlay: ShotOverlay(
          scorecard: const ShotScorecard(
            playerName: '홍길동',
            courseName: '한강 CC',
            hole: 7,
            par: 4,
            shotNumber: 2,
            strokes: 5,
            style: ScorecardStyle.board,
            placement: ScorecardPlacement.bottom,
          ).withRange(const Duration(seconds: 1), const Duration(seconds: 3)),
        ),
      );
      expect(
        ShotContent.fromJson(
          _roundTripJson(scoredContent.toJson())! as Map<Object?, Object?>,
        ).hasSameEditAs(scoredContent),
        isTrue,
      );
      expect(
        ShotOverlay.fromJson(<String, Object?>{}).scorecard.hasContent,
        isFalse,
      );
      final ShotScorecard broken = ShotScorecard.fromJson(<String, Object?>{
        'hole': 40,
        'par': '4',
        'scorecardStyle': 'neon',
        'shownFromMicroseconds': 3000000,
        'shownUntilMicroseconds': 1000000,
      });
      expect(broken, ShotScorecard.empty);
    },
    '왕복하면 같은 점': () {
      const TrajectoryPoint point = TrajectoryPoint(
        time: Duration(microseconds: 1234567),
        position: Offset(0.25, 0.75),
      );
      expect(TrajectoryPoint.fromJson(_roundTripJson(point.toJson())), point);
    },
    '프리셋 모두 왕복하면 같은 스타일': () {
      for (final TrajectoryPreset preset in trajectoryPresets) {
        expect(
          TrajectoryStyle.fromJson(_roundTripJson(preset.style.toJson())),
          preset.style,
          reason: preset.id,
        );
      }
    },
    '단색 스타일은 왕복해도 그라데이션 끝 색이 null': () {
      final TrajectoryStyle style = TrajectoryStyle.fromJson(
        _roundTripJson(TrajectoryStyle.fallback.toJson()),
      );
      expect(style.gradientEndColor, isNull);
      expect(style, TrajectoryStyle.fallback);
    },
    '왕복하면 모든 값이 같음': () {
      final Shot shot = Shot(
        id: 'shot_1',
        videoRelativePath: 'shots/shot_1.mov',
        thumbnailRelativePath: 'shots/shot_1.jpg',
        thumbnailFrameTime: const Duration(milliseconds: 1200),
        videoAspectRatio: 16 / 9,
        content: createTestShotContent(
          style: trajectoryPresets[2].style,
          isMirrored: true,
        ),
        isFavorite: true,
        createdAt: DateTime(2026, 12, 2, 10, 30),
        updatedAt: DateTime(2026, 12, 3, 8),
      );
      final Shot restored = Shot.fromJson(_roundTripJson(shot.toJson()))!;

      expect(restored.id, shot.id);
      expect(restored.videoRelativePath, shot.videoRelativePath);
      expect(restored.thumbnailRelativePath, shot.thumbnailRelativePath);
      expect(restored.thumbnailFrameTime, shot.thumbnailFrameTime);
      // 키가 없는 이전 저장분은 기본 장면
      final Map<String, Object?> legacyJson =
          (_roundTripJson(shot.toJson()) as Map<String, Object?>)
            ..remove('thumbnailFrameMilliseconds');
      expect(Shot.fromJson(legacyJson)!.thumbnailFrameTime, isNull);
      expect(restored.videoAspectRatio, shot.videoAspectRatio);
      expect(restored.content.points, shot.content.points);
      expect(restored.content.style, shot.content.style);
      expect(restored.content.selectedPresetId, isNull);
      expect(restored.content.isMirrored, isTrue);
      expect(restored.isFavorite, isTrue);
      expect(restored.createdAt, shot.createdAt);
      expect(restored.updatedAt, shot.updatedAt);
    },
    '영상 정보·분석 방식·걸린 시간 왕복, 키가 없는 이전 저장분은 null (#216)': () {
      final ShotVideoInfo videoInfo = ShotVideoInfo(
        duration: const Duration(milliseconds: 24300),
        widthPixels: 1080,
        heightPixels: 1920,
        framesPerSecond: 59.94,
        fileBytes: 25 * 1024 * 1024,
        recordedAt: DateTime.utc(2026, 12, 5, 6, 42),
      );
      final Shot shot = createTestShot(id: 'info', createdAt: createdAt)
          .copyWith(videoInfo: videoInfo)
          .withAnalysisFinished(
            confirmedFlights: <BallFlight>[flight],
            possibleShotCount: 1,
            now: completedAt,
            methodKey: 'model-wholeVideo-twentySeconds',
            elapsedMilliseconds: 83000,
          );
      final Shot restored = Shot.fromJson(_roundTripJson(shot.toJson()))!;
      final ShotVideoInfo restoredInfo = restored.videoInfo!;
      expect(restoredInfo.duration, videoInfo.duration);
      expect(restoredInfo.widthPixels, 1080);
      expect(restoredInfo.heightPixels, 1920);
      expect(restoredInfo.framesPerSecond, 59.94);
      expect(restoredInfo.fileBytes, videoInfo.fileBytes);
      expect(restoredInfo.recordedAt, videoInfo.recordedAt);
      expect(restored.analysis!.methodKey, 'model-wholeVideo-twentySeconds');
      expect(restored.analysis!.elapsedMilliseconds, 83000);
      // 편집 저장 뒤에도 영상 정보·분석 방식 유지
      final Shot edited = restored.withUserEdit(restored.content, completedAt);
      expect(edited.videoInfo, same(restoredInfo));
      expect(edited.analysis!.methodKey, 'model-wholeVideo-twentySeconds');
      final Shot legacy = Shot.fromJson(
        _roundTripJson(
          createTestShot(id: 'old', createdAt: createdAt).toJson(),
        ),
      )!;
      expect(legacy.videoInfo, isNull);
      expect(
        ShotAnalysis.fromJson(<String, Object?>{
          'status': 'finished',
        })!.elapsedMilliseconds,
        isNull,
      );
    },
    '다시 찾기 대기 표시 왕복, 키 없는 이전 저장분은 없음과 저장된 횟수 그대로 (#935)': () {
      final Shot shot = createTestShot(
        id: 'refind',
        createdAt: createdAt,
      ).copyWith(refindCount: 1, isRefindPending: true);
      final Shot restored = Shot.fromJson(_roundTripJson(shot.toJson()))!;
      expect(restored.isRefindPending, isTrue);
      expect(restored.refindCount, 1);
      final Map<String, Object?> old = shot.toJson()..remove('isRefindPending');
      expect(Shot.fromJson(_roundTripJson(old))!.isRefindPending, isFalse);
      expect(Shot.fromJson(_roundTripJson(old))!.refindCount, 1);
    },
    '점 0개 샷도 왕복': () {
      final Shot shot = createTestShot(
        id: 'empty',
        createdAt: DateTime(2026, 12, 2),
        content: createTestShotContent(points: const <TrajectoryPoint>[]),
      );
      expect(
        Shot.fromJson(_roundTripJson(shot.toJson()))!.content.points,
        isEmpty,
      );
    },
    '타구 여러 개를 왕복하면 같은 내용': () {
      final ShotContent content = ShotContent(
        flights: <BallFlight>[createFlight(2), createFlight(7)],
        style: trajectoryPresets.first.style,
      );
      final ShotContent restored = ShotContent.fromJson(
        _roundTripJson(content.toJson())! as Map<Object?, Object?>,
      );
      expect(restored.flights, hasLength(2));
      expect(restored.hasSameEditAs(content), isTrue);
      expect(restored.flights[1].impactTime, const Duration(seconds: 7));
    },
    '새 형식은 첫 타구의 점을 points에도 남김': () {
      final ShotContent content = ShotContent(
        flights: <BallFlight>[createFlight(2), createFlight(7)],
        style: trajectoryPresets.first.style,
      );
      final Map<String, Object?> json = content.toJson();
      expect((json['points']! as List<Object?>), hasLength(2));
      expect((json['flights']! as List<Object?>), hasLength(2));
    },
    '스키마 버전을 기록하고 샷·기본 스타일이 왕복': () {
      final ShotLibraryIndex index = ShotLibraryIndex(
        shots: <Shot>[
          createTestShot(id: 'first', createdAt: DateTime(2026, 12, 1)),
          createTestShot(id: 'second', createdAt: DateTime(2026, 12, 2)),
        ],
        defaultStyle: trajectoryPresets[4].style,
      );
      final Object? json = _roundTripJson(index.toJson());
      expect(
        (json! as Map<String, Object?>)[ShotLibraryIndex.schemaVersionKey],
        ShotLibraryIndex.currentSchemaVersion,
      );

      final ShotLibraryIndex restored = ShotLibraryIndex.fromJson(json);
      expect(restored.shots.map((Shot shot) => shot.id), <String>[
        'first',
        'second',
      ]);
      expect(restored.defaultStyle, trajectoryPresets[4].style);
    },
    '분석 기록 왕복: 상태, 시도·꺼진 횟수, 타구·후보 수, 시각, 실패 사유, 적용 대기 타구': () {
      final Shot shot = createTestShot(
        id: 'analyzed',
        createdAt: createdAt,
        analysis: ShotAnalysis(
          status: ShotAnalysisStatus.failed,
          attemptCount: 2,
          interruptedAttemptCount: 1,
          confirmedShotCount: 1,
          possibleShotCount: 3,
          completedAt: completedAt,
          failureReasonName: 'timeout',
          pendingFlights: <BallFlight>[flight],
        ),
      );
      final ShotAnalysis analysis = Shot.fromJson(
        _roundTripJson(shot.toJson()),
      )!.analysis!;
      expect(analysis.status, ShotAnalysisStatus.failed);
      expect(analysis.attemptCount, 2);
      expect(analysis.interruptedAttemptCount, 1);
      expect(analysis.confirmedShotCount, 1);
      expect(analysis.possibleShotCount, 3);
      expect(analysis.completedAt, completedAt);
      expect(analysis.failureReasonName, 'timeout');
      expect(analysis.pendingFlights, <BallFlight>[flight]);
      // 꺼진 횟수 키가 없는 이전 저장본은 0
      expect(
        ShotAnalysis.fromJson(<String, Object?>{
          'status': 'pending',
          'attemptCount': 1,
        })!.interruptedAttemptCount,
        0,
      );
    },
    'ShotContent.hasSameEditAs: 점·스타일·좌우 반전만 비교': () {
      final ShotContent content = createTestShotContent();
      expect(
        content.hasSameEditAs(
          ShotContent(points: List.of(content.points), style: content.style),
        ),
        isTrue,
      );
      expect(
        content.hasSameEditAs(createTestShotContent(isMirrored: true)),
        isFalse,
      );
      expect(
        content.hasSameEditAs(
          createTestShotContent(points: const <TrajectoryPoint>[]),
        ),
        isFalse,
      );
    },
  });
}
