import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 저장된 샷: 영상 사본 위치, 미리보기 위치, 편집 내용, 즐겨찾기, 자동 분석 기록, 만든·고친 시각
@immutable
class Shot {
  const Shot({
    required this.id,
    required this.videoRelativePath,
    this.thumbnailRelativePath,
    this.videoAspectRatio = defaultVideoAspectRatio,
    required this.content,
    this.isFavorite = false,
    this.analysis,
    required this.createdAt,
    required this.updatedAt,
  });

  // 비율을 모를 때 쓰는 세로 영상 비율 (가로 / 세로)
  static const double defaultVideoAspectRatio = 9 / 16;

  // JSON 키
  static const String _idKey = 'id';
  static const String _videoPathKey = 'videoPath';
  static const String _thumbnailPathKey = 'thumbnailPath';
  static const String _videoAspectRatioKey = 'videoAspectRatio';
  static const String _isFavoriteKey = 'isFavorite';
  static const String _analysisKey = 'analysis';
  static const String _createdAtKey = 'createdAt';
  static const String _updatedAtKey = 'updatedAt';

  final String id;

  /// 저장 폴더 기준 상대 경로: shots/{id}.{확장자}
  final String videoRelativePath;

  /// 저장 폴더 기준 상대 경로: shots/{id}.jpg (추출 실패 시 null)
  final String? thumbnailRelativePath;

  /// 영상 가로 / 세로
  final double videoAspectRatio;
  final ShotContent content;
  final bool isFavorite;

  /// 자동 분석 기록 (분석한 적 없거나 이전 형식의 샷은 null)
  final ShotAnalysis? analysis;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 편집 화면 저장: 편집 내용 교체, 분석 기록은 유지하고 적용 대기 타구만 비움
  Shot withUserEdit(ShotContent editedContent, DateTime now) => copyWith(
    content: editedContent,
    analysis: () => analysis?.withoutPendingFlights(),
    updatedAt: now,
  );

  /// 다시 분석 요청: pending, 시도 0회 (적용 대기 타구는 유지)
  Shot withAnalysisRequested() => copyWith(
    analysis: () => ShotAnalysis(
      status: ShotAnalysisStatus.pending,
      pendingFlights: analysis?.pendingFlights ?? const <BallFlight>[],
    ),
  );

  /// 분석 시작: 시도 횟수 +1
  Shot withAnalysisStarted() => copyWith(
    analysis: () => (analysis ?? ShotAnalysis.requested).withAttemptStarted(),
  );

  /// 분석 끝: 저장된 궤적이 없으면 확인된 타구를 궤적으로, 있으면 적용 대기로 보관
  Shot withAnalysisFinished({
    required List<BallFlight> confirmedFlights,
    required int possibleShotCount,
    required DateTime now,
  }) {
    final bool hasSavedFlights = content.flights.isNotEmpty;
    final bool shouldApplyFlights =
        !hasSavedFlights && confirmedFlights.isNotEmpty;
    return copyWith(
      content: shouldApplyFlights
          ? content.copyWith(flights: confirmedFlights)
          : null,
      analysis: () => ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        attemptCount: analysis?.attemptCount ?? 0,
        confirmedShotCount: confirmedFlights.length,
        possibleShotCount: possibleShotCount,
        completedAt: now,
        pendingFlights: hasSavedFlights
            ? confirmedFlights
            : const <BallFlight>[],
      ),
      updatedAt: shouldApplyFlights ? now : null,
    );
  }

  /// 분석 실패: 사유와 시각 기록 (궤적과 적용 대기 타구는 그대로)
  Shot withAnalysisFailed({
    required String failureReasonName,
    required DateTime now,
  }) => copyWith(
    analysis: () => ShotAnalysis(
      status: ShotAnalysisStatus.failed,
      attemptCount: analysis?.attemptCount ?? 0,
      completedAt: now,
      failureReasonName: failureReasonName,
      pendingFlights: analysis?.pendingFlights ?? const <BallFlight>[],
    ),
  );

  Shot copyWith({
    ShotContent? content,
    bool? isFavorite,
    ShotAnalysis? Function()? analysis,
    DateTime? updatedAt,
  }) {
    return Shot(
      id: id,
      videoRelativePath: videoRelativePath,
      thumbnailRelativePath: thumbnailRelativePath,
      videoAspectRatio: videoAspectRatio,
      content: content ?? this.content,
      isFavorite: isFavorite ?? this.isFavorite,
      analysis: analysis != null ? analysis() : this.analysis,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    _idKey: id,
    _videoPathKey: videoRelativePath,
    _thumbnailPathKey: thumbnailRelativePath,
    _videoAspectRatioKey: videoAspectRatio,
    ...content.toJson(),
    _isFavoriteKey: isFavorite,
    _analysisKey: analysis?.toJson(),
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
    final Object? videoAspectRatioValue = json[_videoAspectRatioKey];
    final DateTime createdAt =
        _readDateTime(json[_createdAtKey]) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return Shot(
      id: idValue,
      videoRelativePath: videoPathValue,
      thumbnailRelativePath:
          thumbnailPathValue is String && thumbnailPathValue.isNotEmpty
          ? thumbnailPathValue
          : null,
      videoAspectRatio:
          videoAspectRatioValue is num &&
              videoAspectRatioValue.isFinite &&
              videoAspectRatioValue > 0
          ? videoAspectRatioValue.toDouble()
          : defaultVideoAspectRatio,
      content: ShotContent.fromJson(json),
      isFavorite: json[_isFavoriteKey] == true,
      analysis: ShotAnalysis.fromJson(json[_analysisKey]),
      createdAt: createdAt,
      updatedAt: _readDateTime(json[_updatedAtKey]) ?? createdAt,
    );
  }

  static DateTime? _readDateTime(Object? dateTimeValue) =>
      dateTimeValue is String ? DateTime.tryParse(dateTimeValue) : null;
}
