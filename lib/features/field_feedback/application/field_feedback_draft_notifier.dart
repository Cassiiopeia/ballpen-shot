import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_providers.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 보내기 상태: editing 작성 중, sending 올리는 중, sent 보냄, failed 실패(다시 보내기)
enum FieldFeedbackSendStatus { editing, sending, sent, failed }

/// 피드백 초안: 대상 영상, 전체 메모, 시점 목록, 보내기 상태·진행률, 서버가 만든 이슈 주소
@immutable
class FieldFeedbackDraft {
  const FieldFeedbackDraft({
    this.videoPath,
    this.memo = '',
    this.moments = const <FieldFeedbackMoment>[],
    this.status = FieldFeedbackSendStatus.editing,
    this.sentFraction = 0,
    this.issueUrl,
  });

  final String? videoPath;
  final String memo;
  final List<FieldFeedbackMoment> moments;
  final FieldFeedbackSendStatus status;
  // 0..1
  final double sentFraction;
  final String? issueUrl;

  bool get isSending => status == FieldFeedbackSendStatus.sending;

  FieldFeedbackDraft copyWith({
    String? memo,
    List<FieldFeedbackMoment>? moments,
    FieldFeedbackSendStatus? status,
    double? sentFraction,
    String? issueUrl,
  }) => FieldFeedbackDraft(
    videoPath: videoPath,
    memo: memo ?? this.memo,
    moments: moments ?? this.moments,
    status: status ?? this.status,
    sentFraction: sentFraction ?? this.sentFraction,
    issueUrl: issueUrl ?? this.issueUrl,
  );
}

/// 편집 화면 피드백 초안 (시트를 닫았다 열어도 같은 영상이면 유지, 올리는 중에 닫아도 끝까지 보냄)
final fieldFeedbackDraftProvider =
    NotifierProvider<FieldFeedbackDraftNotifier, FieldFeedbackDraft>(
      FieldFeedbackDraftNotifier.new,
    );

/// 피드백 초안 관리: 영상 지정, 메모·시점 편집, 묶음 업로드(원본 영상 + debug.json + note.json)
class FieldFeedbackDraftNotifier extends Notifier<FieldFeedbackDraft> {
  static const String _logTag = 'field feedback bundle';

  @override
  FieldFeedbackDraft build() => const FieldFeedbackDraft();

  /// 시트 열기: 다른 영상이거나 이미 보낸 초안이면 새로 시작
  void openFor(String videoPath) {
    if (state.isSending) return;
    if (state.videoPath != videoPath ||
        state.status == FieldFeedbackSendStatus.sent) {
      state = FieldFeedbackDraft(videoPath: videoPath);
    }
  }

  void updateMemo(String memo) => state = state.copyWith(memo: memo);

  /// 시점 추가 (같은 위치는 한 번만)
  void addMoment(Duration position) {
    if (state.moments.any(
      (FieldFeedbackMoment moment) => moment.position == position,
    )) {
      return;
    }
    state = state.copyWith(
      moments: <FieldFeedbackMoment>[
        ...state.moments,
        (position: position, memo: ''),
      ],
    );
  }

  void updateMomentMemo(Duration position, String memo) {
    state = state.copyWith(
      moments: <FieldFeedbackMoment>[
        for (final FieldFeedbackMoment moment in state.moments)
          moment.position == position
              ? (position: position, memo: memo)
              : moment,
      ],
    );
  }

  void removeMoment(Duration position) {
    state = state.copyWith(
      moments: <FieldFeedbackMoment>[
        for (final FieldFeedbackMoment moment in state.moments)
          if (moment.position != position) moment,
      ],
    );
  }

  /// 보내기: iOS 종료 진단 다시 읽기 > 서버 세션 확보 > 묶음 업로드(진행률) > 보냄·실패 (다시 보내기는 같은 세션으로, 서버가 이전 판을 보존)
  Future<void> send({
    required String modeName,
    required AutoTrackResult? editorResult,
  }) async {
    final String? videoPath = state.videoPath;
    if (videoPath == null || state.isSending) return;
    state = state.copyWith(
      status: FieldFeedbackSendStatus.sending,
      sentFraction: 0,
    );
    final FieldFeedbackServices services = ref.read(
      fieldFeedbackServicesProvider,
    );
    try {
      await ref.read(previousProcessReportProvider)?.refreshIosDiagnostics();
      final Map<String, Object?>? analysisJudgement =
          await _readAnalysisJudgement(videoPath);
      final String sessionId = await services.sender.ensureServerSessionFor(
        videoPath: videoPath,
        modeName: modeName,
      );
      final FieldFeedbackBundleReceipt receipt = await services.server
          .uploadBundle(
            sessionId,
            _buildBundle(videoPath, services, editorResult, analysisJudgement),
            onProgress: (double sentFraction) =>
                state = state.copyWith(sentFraction: sentFraction),
          );
      AppLogger.info(
        _logTag,
        'sent : ${LogValueSanitizer.describeVideoFile(videoPath)}'
        ' moments=${state.moments.length} issue=${receipt.issueStatus}',
      );
      state = state.copyWith(
        status: FieldFeedbackSendStatus.sent,
        sentFraction: 1,
        issueUrl: receipt.issueUrl,
      );
    } catch (error) {
      AppLogger.warning(_logTag, 'send failed', error: error);
      state = state.copyWith(status: FieldFeedbackSendStatus.failed);
    }
  }

  FieldFeedbackBundle _buildBundle(
    String videoPath,
    FieldFeedbackServices services,
    AutoTrackResult? editorResult,
    Map<String, Object?>? analysisJudgement,
  ) => (
    videoPath: videoPath,
    debugJsonBytes: FieldFeedbackBundleBuilder.buildDebugJsonBytes(
      session: services.sender.findSessionFor(videoPath),
      editorResult: editorResult,
      createdAt: DateTime.now(),
      shotAnalysis: _findShot(videoPath)?.analysis,
      analysisJudgement: analysisJudgement,
      previousProcess: ref.read(previousProcessReportProvider)?.toJson(),
      lastAnalysis: services.sender.latestSession?.toLastAnalysisJson(
        savedAt: DateTime.now(),
      ),
    ),
    noteJsonBytes: FieldFeedbackBundleBuilder.buildNoteJsonBytes(
      memo: state.memo,
      moments: state.moments,
    ),
  );

  /// 이 영상의 판단값 JSON: 이 프로세스의 최근 판단값 > 샷 폴더 파일 (읽기 실패는 null, 보내기는 계속)
  Future<Map<String, Object?>?> _readAnalysisJudgement(String videoPath) async {
    final Map<String, Object?>? recentJudgement =
        AnalysisJudgementLog.findLatestFor(videoPath)?.toJson();
    final String? shotId = _findShot(videoPath)?.id;
    if (recentJudgement != null || shotId == null) return recentJudgement;
    try {
      return await ref
          .read(shotRepositoryProvider)
          .loadAnalysisJudgement(shotId);
    } catch (error) {
      AppLogger.warning(_logTag, 'judgement read failed', error: error);
      return null;
    }
  }

  /// 이 영상의 보관함 샷 (영상 경로가 같은 샷, 없으면 null)
  Shot? _findShot(String videoPath) {
    final ShotLibraryState? library = ref.read(shotLibraryProvider).value;
    if (library == null) return null;
    for (final Shot shot in library.shots) {
      if (library.resolveFilePath(shot.videoRelativePath) == videoPath) {
        return shot;
      }
    }
    return null;
  }
}
