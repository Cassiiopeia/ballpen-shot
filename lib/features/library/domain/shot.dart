import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight_match.dart';
import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 저장된 샷: 영상 사본 위치, 미리보기 위치, 영상 정보, 편집 내용, 즐겨찾기, 자동 분석 기록, 직접 고친 선 여부, 만든·고친 시각
@immutable
class Shot {
  const Shot({
    required this.id,
    required this.videoRelativePath,
    this.thumbnailRelativePath,
    this.thumbnailFrameTime,
    this.videoAspectRatio = defaultVideoAspectRatio,
    this.videoInfo,
    required this.content,
    this.isFavorite = false,
    this.analysis,
    this.clearedAnalysisRange,
    this.hasUserEditedFlights = false,
    this.isDailyAnalysisUncounted = false,
    this.dailyCountedDay,
    this.refindCount = 0,
    this.isRefindPending = false,
    this.gallerySavedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  // 변환 전 HDR 원본 보존 파일 이름 끝: {영상}.hdr_original
  static const String hdrOriginalSuffix = '.hdr_original';

  /// 예전 HDR 영상을 SDR 로 바꾼 샷의 보존 원본 위치 (바꾼 적 없으면 파일 없음)
  String get hdrOriginalRelativePath => '$videoRelativePath$hdrOriginalSuffix';

  // 비율을 모를 때 쓰는 세로 영상 비율 (가로 / 세로)
  static const double defaultVideoAspectRatio = 9 / 16;

  // JSON 키
  static const String _idKey = 'id';
  static const String _videoPathKey = 'videoPath';
  static const String _thumbnailPathKey = 'thumbnailPath';
  static const String _thumbnailFrameMillisecondsKey =
      'thumbnailFrameMilliseconds';
  static const String _videoAspectRatioKey = 'videoAspectRatio';
  static const String _videoInfoKey = 'videoInfo';
  static const String _isFavoriteKey = 'isFavorite';
  static const String _analysisKey = 'analysis';
  static const String _clearedAnalysisRangeKey = 'clearedAnalysisRange';
  static const String _hasUserEditedFlightsKey = 'hasUserEditedFlights';
  static const String _isDailyAnalysisUncountedKey = 'isDailyAnalysisUncounted';
  static const String _dailyCountedDayKey = 'dailyCountedDay';
  static const String _refindCountKey = 'refindCount';
  static const String _isRefindPendingKey = 'isRefindPending';
  static const String _gallerySavedAtKey = 'gallerySavedAt';
  static const String _createdAtKey = 'createdAt';
  static const String _updatedAtKey = 'updatedAt';

  final String id;

  /// 저장 폴더 기준 상대 경로: shots/{id}.{확장자}
  final String videoRelativePath;

  /// 저장 폴더 기준 상대 경로: shots/{id}.jpg, 다른 장면이면 shots/{id}_f{밀리초}.jpg (추출 실패 시 null)
  final String? thumbnailRelativePath;

  /// 미리보기 사진의 영상 시각 (null: 기본 장면, 카메라가 따라간 샷은 끝 프레임, 지워도 영상에서 다시 만드는 파생 값)
  final Duration? thumbnailFrameTime;

  /// 영상 가로 / 세로
  final double videoAspectRatio;

  /// 영상 정보 (저장 때 읽지 못했거나 이전 형식의 샷은 null, 정보 보기를 처음 열 때 채움)
  final ShotVideoInfo? videoInfo;
  final ShotContent content;
  final bool isFavorite;

  /// 자동 분석 기록 (분석한 적 없거나 이전 형식의 샷은 null)
  final ShotAnalysis? analysis;

  /// 분석을 취소해 기록을 지울 때 남긴 구간 (다시 분석할 때 이어받음, 없으면 null)
  final AnalysisRange? clearedAnalysisRange;

  /// 편집 화면에서 궤적을 바꿔 저장했는지 (다시 분석으로 교체하기 전 확인용, 자동 결과로 교체되면 false)
  final bool hasUserEditedFlights;

  /// 영상만 넣고 아직 분석을 시작하지 않음: 분석 기록이 없고 하루 분석 수에도 안 셈 (#1120)
  bool get isWaitingForAnalysis => analysis == null && isDailyAnalysisUncounted;

  /// 새 영상인데 아직 하루 분석 수에 넣지 않음 (분석을 시작하면 한 번 셈, 이전 저장분은 false)
  final bool isDailyAnalysisUncounted;

  /// 하루 분석 수에 셌고 아직 결과가 없는 날 (실패·타구 0개면 돌려줌, 없으면 null)
  final DateTime? dailyCountedDay;

  /// 타구를 다시 찾아 결과를 얻은 수 (이전 저장분은 0)
  final int refindCount;

  /// 다시 찾기를 요청했고 아직 결과가 없음: 결과가 나오면 한 번 셈 (취소·못 찾음·실패는 세지 않음)
  final bool isRefindPending;

  /// 영상을 갤러리에 마지막으로 저장한 시각 (null: 저장한 적 없거나 기록 전에 저장해 알 수 없음)
  final DateTime? gallerySavedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 편집 화면 저장: 편집 내용 교체, 궤적이 바뀌면 직접 고친 선으로 표시, 분석 기록은 유지하고 적용 대기 타구·교체 요청만 비움
  Shot withUserEdit(ShotContent editedContent, DateTime now) => copyWith(
    content: editedContent,
    analysis: () => analysis?.withUserEditSaved(),
    hasUserEditedFlights:
        hasUserEditedFlights ||
        !listEquals(editedContent.flights, content.flights),
    updatedAt: now,
  );

  /// 다시 찾아 결과를 얻음: 요청해 둔 것이 있으면 1회 셈
  Shot withRefindResult() => isRefindPending
      ? copyWith(refindCount: refindCount + 1, isRefindPending: false)
      : this;

  /// 분석 취소: 기록은 지우고 그 분석의 구간만 남김 (전체였으면 남기지 않음, 기록이 없으면 그대로)
  Shot withAnalysisCleared() => analysis == null
      ? this
      : copyWith(
          analysis: () => null,
          clearedAnalysisRange: () => analysis!.analysisRange,
        );

  /// 다시 분석 요청: pending, 시도 0회 (구간과 적용 대기 타구는 유지), shouldReplaceFlights면 끝날 때 궤적 교체, 직접 요청한 분석으로 표시
  Shot withAnalysisRequested({bool shouldReplaceFlights = false}) => copyWith(
    analysis: () => ShotAnalysis(
      analysisRange: analysis != null
          ? analysis!.analysisRange
          : clearedAnalysisRange,
      status: ShotAnalysisStatus.pending,
      pendingFlights: analysis?.pendingFlights ?? const <BallFlight>[],
      shouldReplaceFlights: shouldReplaceFlights,
      isUserRequested: true,
    ),
    // 구간은 새 분석 기록이 가짐
    clearedAnalysisRange: () => null,
  );

  /// 분석 시작: 시도 횟수 +1
  Shot withAnalysisStarted() => copyWith(
    analysis: () => (analysis ?? ShotAnalysis.requested).withAttemptStarted(),
  );

  /// 샷 처리와 무관한 종료로 끊긴 분석 시도 되돌리기 (분석 기록이 없으면 그대로)
  Shot withAnalysisAttemptReverted() =>
      copyWith(analysis: () => analysis?.withAttemptReverted());

  /// 분석 도중 앱이 꺼진 횟수 +1 (분석 기록이 없으면 그대로)
  Shot withAnalysisInterrupted() =>
      copyWith(analysis: () => analysis?.withAttemptInterrupted());

  /// 멈춤에서 이어 하기 (분석 기록이 없으면 그대로)
  Shot withAnalysisPausedResumed() =>
      copyWith(analysis: () => analysis?.withPausedResumed());

  /// 분석 끝: 저장된 궤적이 없거나 교체 요청이면 확인된 타구를 궤적으로, 아니면 아직 적용하지 않은 타구를 적용 대기로 보관
  /// 확인된 타구가 없으면 저장된 궤적은 그대로 (교체 요청이어도 지우지 않음), 분석 방식·걸린 시간 기록
  /// 다시 찾기 요청이 있고 타구(후보 포함)를 얻었으면 1회 셈
  /// shouldAutoTrim: 저장 궤적이 없던 샷에 처음 타구가 생기면 자동 구간 적용
  Shot withAnalysisFinished({
    required List<BallFlight> confirmedFlights,
    required int possibleShotCount,
    required DateTime now,
    String? methodKey,
    int? elapsedMilliseconds,
    bool shouldAutoTrim = false,
  }) {
    final bool hasSavedFlights = content.flights.isNotEmpty;
    final bool isReplacementRequested = analysis?.shouldReplaceFlights ?? false;
    final bool shouldApplyFlights =
        confirmedFlights.isNotEmpty &&
        (!hasSavedFlights || isReplacementRequested);
    ShotContent? appliedContent = shouldApplyFlights
        ? content.copyWith(flights: confirmedFlights)
        : null;
    // 자동 자르기: 처음 타구가 생길 때만 (다시 분석한 저장 궤적의 구간은 그대로)
    final Duration? videoDuration = videoInfo?.duration;
    if (videoDuration != null) {
      // 교체한 타구에 기존 자동 구간을 맞춤 (보관함 길이 = 저장 길이)
      appliedContent = appliedContent?.withResolvedTrim(videoDuration);
      if (shouldAutoTrim && !hasSavedFlights) {
        appliedContent = appliedContent?.withAutoTrim(videoDuration);
      }
    }
    final Shot finished = copyWith(
      content: appliedContent,
      hasUserEditedFlights: shouldApplyFlights ? false : null,
      analysis: () => ShotAnalysis(
        analysisRange: analysis?.analysisRange,
        status: ShotAnalysisStatus.finished,
        attemptCount: analysis?.attemptCount ?? 0,
        confirmedShotCount: confirmedFlights.length,
        possibleShotCount: possibleShotCount,
        completedAt: now,
        methodKey: methodKey,
        elapsedMilliseconds: elapsedMilliseconds,
        pendingFlights: hasSavedFlights && !shouldApplyFlights
            ? _toUnapplied(
                confirmedFlights,
                isUserRequested: analysis?.isUserRequested ?? false,
              )
            : const <BallFlight>[],
        isUserRequested: analysis?.isUserRequested ?? false,
        isStageSkippedForMemory: analysis?.hasUsedLowMemoryRetry ?? false,
      ),
      updatedAt: shouldApplyFlights ? now : null,
    );
    final bool hasResult = confirmedFlights.isNotEmpty || possibleShotCount > 0;
    return hasResult ? finished.withRefindResult() : finished;
  }

  /// 아직 적용하지 않은 적용 대기 타구 (이전 판이 남긴 중복도 거름)
  List<BallFlight> get unappliedPendingFlights => _toUnapplied(
    analysis?.pendingFlights ?? const <BallFlight>[],
    isUserRequested: analysis?.isUserRequested ?? false,
  );

  /// 이미 적용한 타구 제외: 타격 시각이 같은 것, 직접 요청한 분석이면 선까지 같은 것만
  List<BallFlight> _toUnapplied(
    List<BallFlight> flights, {
    required bool isUserRequested,
  }) => <BallFlight>[
    for (final BallFlight flight in flights)
      if (!content.flights.any(
        isUserRequested ? flight.isSameLineAs : flight.isSameImpactAs,
      ))
        flight,
  ];

  /// 분석 실패: 사유와 시각 기록 (궤적, 적용 대기 타구, 시도·꺼진 횟수는 그대로)
  Shot withAnalysisFailed({
    required String failureReasonName,
    required DateTime now,
  }) => copyWith(
    analysis: () => ShotAnalysis(
      analysisRange: analysis?.analysisRange,
      status: ShotAnalysisStatus.failed,
      attemptCount: analysis?.attemptCount ?? 0,
      interruptedAttemptCount: analysis?.interruptedAttemptCount ?? 0,
      completedAt: now,
      failureReasonName: failureReasonName,
      pendingFlights: analysis?.pendingFlights ?? const <BallFlight>[],
      isUserRequested: analysis?.isUserRequested ?? false,
    ),
  );

  /// 미리보기 교체: 새 사진 위치와 그 사진의 영상 시각 (null: 기본 장면)
  Shot withThumbnail({
    required String relativePath,
    required Duration? frameTime,
  }) => Shot(
    id: id,
    videoRelativePath: videoRelativePath,
    thumbnailRelativePath: relativePath,
    thumbnailFrameTime: frameTime,
    videoAspectRatio: videoAspectRatio,
    videoInfo: videoInfo,
    content: content,
    isFavorite: isFavorite,
    analysis: analysis,
    clearedAnalysisRange: clearedAnalysisRange,
    hasUserEditedFlights: hasUserEditedFlights,
    isDailyAnalysisUncounted: isDailyAnalysisUncounted,
    dailyCountedDay: dailyCountedDay,
    refindCount: refindCount,
    isRefindPending: isRefindPending,
    gallerySavedAt: gallerySavedAt,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  Shot copyWith({
    String? thumbnailRelativePath,
    ShotVideoInfo? videoInfo,
    ShotContent? content,
    bool? isFavorite,
    ShotAnalysis? Function()? analysis,
    AnalysisRange? Function()? clearedAnalysisRange,
    bool? hasUserEditedFlights,
    bool? isDailyAnalysisUncounted,
    DateTime? Function()? dailyCountedDay,
    int? refindCount,
    bool? isRefindPending,
    DateTime? gallerySavedAt,
    DateTime? updatedAt,
  }) {
    return Shot(
      id: id,
      videoRelativePath: videoRelativePath,
      thumbnailRelativePath:
          thumbnailRelativePath ?? this.thumbnailRelativePath,
      thumbnailFrameTime: thumbnailFrameTime,
      videoAspectRatio: videoAspectRatio,
      videoInfo: videoInfo ?? this.videoInfo,
      content: content ?? this.content,
      isFavorite: isFavorite ?? this.isFavorite,
      analysis: analysis != null ? analysis() : this.analysis,
      clearedAnalysisRange: clearedAnalysisRange != null
          ? clearedAnalysisRange()
          : this.clearedAnalysisRange,
      hasUserEditedFlights: hasUserEditedFlights ?? this.hasUserEditedFlights,
      isDailyAnalysisUncounted:
          isDailyAnalysisUncounted ?? this.isDailyAnalysisUncounted,
      dailyCountedDay: dailyCountedDay != null
          ? dailyCountedDay()
          : this.dailyCountedDay,
      refindCount: refindCount ?? this.refindCount,
      isRefindPending: isRefindPending ?? this.isRefindPending,
      gallerySavedAt: gallerySavedAt ?? this.gallerySavedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    _idKey: id,
    _videoPathKey: videoRelativePath,
    _thumbnailPathKey: thumbnailRelativePath,
    if (thumbnailFrameTime != null)
      _thumbnailFrameMillisecondsKey: thumbnailFrameTime!.inMilliseconds,
    _videoAspectRatioKey: videoAspectRatio,
    _videoInfoKey: videoInfo?.toJson(),
    ...content.toJson(),
    _isFavoriteKey: isFavorite,
    _analysisKey: analysis?.toJson(),
    if (clearedAnalysisRange != null)
      _clearedAnalysisRangeKey: clearedAnalysisRange!.toJson(),
    _hasUserEditedFlightsKey: hasUserEditedFlights,
    if (isDailyAnalysisUncounted) _isDailyAnalysisUncountedKey: true,
    if (dailyCountedDay != null)
      _dailyCountedDayKey: dailyCountedDay!.toIso8601String(),
    if (refindCount > 0) _refindCountKey: refindCount,
    if (isRefindPending) _isRefindPendingKey: true,
    if (gallerySavedAt != null)
      _gallerySavedAtKey: gallerySavedAt!.toIso8601String(),
    _createdAtKey: createdAt.toIso8601String(),
    _updatedAtKey: updatedAt.toIso8601String(),
  };

  /// JSON > 샷 (필수값 2개: id, videoPath 가 없으면 null, 그 외는 기본값)
  static Shot? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? idValue = json[_idKey];
    final Object? videoPathValue = json[_videoPathKey];
    if (idValue is! String || idValue.isEmpty) return null;
    if (videoPathValue is! String || videoPathValue.isEmpty) return null;
    final Object? thumbnailPathValue = json[_thumbnailPathKey];
    final Object? thumbnailFrameValue = json[_thumbnailFrameMillisecondsKey];
    final Object? videoAspectRatioValue = json[_videoAspectRatioKey];
    final DateTime createdAt =
        _readDateTime(json[_createdAtKey]) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final ShotContent content = ShotContent.fromJson(json);
    final ShotAnalysis? analysis = ShotAnalysis.fromJson(json[_analysisKey]);
    final DateTime updatedAt = _readDateTime(json[_updatedAtKey]) ?? createdAt;
    final Object? hasUserEditedFlightsValue = json[_hasUserEditedFlightsKey];
    final Object? refindCountValue = json[_refindCountKey];
    return Shot(
      id: idValue,
      videoRelativePath: videoPathValue,
      thumbnailRelativePath:
          thumbnailPathValue is String && thumbnailPathValue.isNotEmpty
          ? thumbnailPathValue
          : null,
      thumbnailFrameTime: thumbnailFrameValue is int && thumbnailFrameValue > 0
          ? Duration(milliseconds: thumbnailFrameValue)
          : null,
      videoAspectRatio:
          videoAspectRatioValue is num &&
              videoAspectRatioValue.isFinite &&
              videoAspectRatioValue > 0
          ? videoAspectRatioValue.toDouble()
          : defaultVideoAspectRatio,
      videoInfo: ShotVideoInfo.fromJson(json[_videoInfoKey]),
      content: content,
      isFavorite: json[_isFavoriteKey] == true,
      analysis: analysis,
      clearedAnalysisRange: AnalysisRange.fromJson(
        json[_clearedAnalysisRangeKey],
      ),
      hasUserEditedFlights: hasUserEditedFlightsValue is bool
          ? hasUserEditedFlightsValue
          : _isLegacyUserEditedFlights(content, analysis, updatedAt),
      isDailyAnalysisUncounted: json[_isDailyAnalysisUncountedKey] == true,
      dailyCountedDay: _readDateTime(json[_dailyCountedDayKey]),
      refindCount: refindCountValue is int && refindCountValue > 0
          ? refindCountValue
          : 0,
      isRefindPending: json[_isRefindPendingKey] == true,
      gallerySavedAt: _readDateTime(json[_gallerySavedAtKey]),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// 기록이 없는 이전 저장분: 궤적이 있고 분석 결과 반영 뒤에 고친 흔적(분석 기록 없음, 끝난 시각보다 늦은 수정)이면 직접 고친 선으로 봄
  /// 구분할 수 없는 경우는 고친 선으로 보고 확인을 받는 쪽을 택함
  static bool _isLegacyUserEditedFlights(
    ShotContent content,
    ShotAnalysis? analysis,
    DateTime updatedAt,
  ) {
    if (content.flights.isEmpty) return false;
    final DateTime? completedAt = analysis?.completedAt;
    return completedAt == null || updatedAt.isAfter(completedAt);
  }

  static DateTime? _readDateTime(Object? dateTimeValue) =>
      dateTimeValue is String ? DateTime.tryParse(dateTimeValue) : null;
}
