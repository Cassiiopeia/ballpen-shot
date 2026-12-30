import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/daily_limit_sheet.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/partial_start_sheet.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';

/// 저장된 등급과 오늘 분석 수를 읽은 뒤의 남은 새 영상 수 (제한 없으면 null)
Future<int?> readRemainingAnalysisCount(WidgetRef ref) async {
  await ref.read(featureAccessProvider.notifier).restored;
  await ref.read(dailyAnalysisCountProvider.notifier).restored;
  ref.read(dailyAnalysisCountProvider.notifier).refresh();
  return ref.read(remainingAnalysisCountProvider);
}

/// 가져오지 않는 영상의 임시 사본 삭제
Future<void> deleteUnanalyzedVideos(List<String> videoPaths) async {
  const TemporaryVideoCopies temporaryCopies = TemporaryVideoCopies();
  for (final String path in videoPaths) {
    await temporaryCopies.delete(path);
  }
}

/// 분석 시작·다시 분석 전: 아직 세지 않은 새 영상은 남은 분석 수 안에서, 센 영상은 다시 찾기 무료 1회 (요청만 남기고 결과가 나오면 셈)
/// (결과를 못 얻은 분석의 재시도는 세지 않음, reservedNewVideoCount: 같은 묶음에서 먼저 통과한 새 영상 수)
/// 진행해도 되면 true, 아니면 안내 시트를 보이고 false
Future<bool> confirmRefind(
  BuildContext context,
  WidgetRef ref,
  String shotId, {
  int reservedNewVideoCount = 0,
}) async {
  await ref.read(featureAccessProvider.notifier).restored;
  final Shot? shot = ref.read(shotLibraryProvider).value?.findShot(shotId);
  if (shot == null) return true;
  // 시작 전에 취소한 새 영상 등: 상태와 무관하게 남은 수 확인
  if (shot.isDailyAnalysisUncounted) {
    final int? remaining = await readRemainingAnalysisCount(ref);
    if (remaining == null || remaining > reservedNewVideoCount) return true;
    return context.mounted && await showDailyLimitSheet(context, ref);
  }
  // 실패·중단·취소로 결과가 없는 분석의 재시도는 무료
  final ShotAnalysisStatus? status = shot.analysis?.status;
  if (status == ShotAnalysisStatus.failed ||
      status == ShotAnalysisStatus.pending ||
      (status == null && shot.content.flights.isEmpty)) {
    return true;
  }
  if (!ref.read(featureAccessProvider).canRefind(shot.refindCount)) {
    if (!context.mounted) return false;
    await showProOfferSheet(context, ref);
    if (ref.read(featureAccessProvider).isLimited) return false;
  }
  await ref.read(shotAnalysisRecorderProvider).recordRefindRequested(shotId);
  return true;
}

/// 새 영상을 남은 수보다 많이 골랐으면 한 번 물음 > 시작할 샷 (닫으면 빈 목록, PRO 를 사면 전부)
/// 남기는 새 영상은 받은 순서(격자 순서)의 앞에서부터
Future<List<String>> _confirmPartialStart(
  BuildContext context,
  WidgetRef ref,
  List<String> shotIds,
) async {
  final int? remaining = await readRemainingAnalysisCount(ref);
  final ShotLibraryState? library = ref.read(shotLibraryProvider).value;
  // 남은 수 0 은 영상마다 확인의 '다 썼어요' 안내
  if (remaining == null || remaining == 0 || library == null) return shotIds;
  final List<Shot> newShots = <Shot>[
    for (final String shotId in shotIds)
      if (library.findShot(shotId) case final Shot shot
          when shot.isDailyAnalysisUncounted)
        shot,
  ];
  if (newShots.length <= remaining) return shotIds;
  if (!context.mounted) return const <String>[];
  final PartialStartChoice? choice = await showPartialStartSheet(
    context,
    startingShots: newShots.sublist(0, remaining),
    library: library,
  );
  switch (choice) {
    case null:
      return const <String>[];
    case PartialStartChoice.showPro:
      if (!context.mounted) return const <String>[];
      await showProOfferSheet(context, ref);
      final bool isStillLimited = ref.read(featureAccessProvider).isLimited;
      return isStillLimited ? const <String>[] : shotIds;
    case PartialStartChoice.start:
      final Set<String> skippedShotIds = <String>{
        for (final Shot shot in newShots.skip(remaining)) shot.id,
      };
      return <String>[
        for (final String shotId in shotIds)
          if (!skippedShotIds.contains(shotId)) shotId,
      ];
  }
}

/// 고른 샷 다시 분석 전: 남은 수보다 많으면 먼저 물음 > 영상마다 확인 > 통과한 샷 (막힌 영상마다 안내가 뜨지 않게 첫 거절에서 멈춤)
Future<List<String>> confirmRefinds(
  BuildContext context,
  WidgetRef ref,
  List<String> shotIds,
) async {
  final List<String> acceptedShotIds = <String>[];
  // 아직 대기열에 없는 통과분도 남은 수에서 뺌
  int acceptedNewVideoCount = 0;
  final List<String> requestedShotIds = await _confirmPartialStart(
    context,
    ref,
    shotIds,
  );
  for (final String shotId in requestedShotIds) {
    final bool isNewVideo =
        ref
            .read(shotLibraryProvider)
            .value
            ?.findShot(shotId)
            ?.isDailyAnalysisUncounted ??
        false;
    if (!context.mounted ||
        !await confirmRefind(
          context,
          ref,
          shotId,
          reservedNewVideoCount: acceptedNewVideoCount,
        )) {
      break;
    }
    acceptedShotIds.add(shotId);
    if (isNewVideo) acceptedNewVideoCount++;
  }
  return acceptedShotIds;
}
