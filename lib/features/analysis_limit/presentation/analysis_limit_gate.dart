import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/daily_limit_sheet.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장된 등급과 오늘 분석 수를 읽은 뒤의 남은 새 영상 수 (제한 없으면 null)
Future<int?> readRemainingAnalysisCount(WidgetRef ref) async {
  await ref.read(featureAccessProvider.notifier).restored;
  await ref.read(dailyAnalysisCountProvider.notifier).restored;
  ref.read(dailyAnalysisCountProvider.notifier).refresh();
  return ref.read(remainingAnalysisCountProvider);
}

/// 새 영상 분석 전: 남은 수가 모자라면 알리고 남은 수만큼만 고름 > 분석할 영상 (진행하지 않으면 빈 목록)
/// 고르지 않은 영상의 임시 사본은 지움
Future<List<String>> confirmNewVideos(
  BuildContext context,
  WidgetRef ref,
  List<String> videoPaths,
) async {
  final int? remaining = await readRemainingAnalysisCount(ref);
  if (remaining == null || remaining >= videoPaths.length) return videoPaths;
  List<String> accepted = const <String>[];
  if (context.mounted) {
    if (remaining == 0) {
      if (await showDailyLimitSheet(context, ref)) accepted = videoPaths;
    } else if (await showBsConfirmDialog(
      context: context,
      title: AppLocalizations.of(context).limitRemaining(remaining),
      confirmLabel: AppLocalizations.of(context).limitAnalyzeOnly(remaining),
      cancelLabel: AppLocalizations.of(context).commonCancel,
    )) {
      accepted = videoPaths.sublist(0, remaining);
    }
  }
  // 창이 떠 있는 동안 다른 영상이 자리를 썼을 수 있음: 지금 남은 수만큼만 (PRO 구매로 풀렸으면 null) (#827)
  // 화면이 사라지면 다시 읽지 않고 마지막으로 본 수를 씀 (null 은 "제한 없음"이라 "못 읽음"과 섞지 않음)
  int? latestRemaining = remaining;
  if (context.mounted) {
    latestRemaining = ref.read<int?>(remainingAnalysisCountProvider);
  }
  // 그사이 자리가 다 찼으면 조용히 끝내지 않고 한도 안내 (PRO 를 사면 그대로 진행)
  if (latestRemaining == 0 && accepted.isNotEmpty && context.mounted) {
    await showDailyLimitSheet(context, ref);
    if (context.mounted) {
      latestRemaining = ref.read<int?>(remainingAnalysisCountProvider);
    }
  }
  if (latestRemaining != null && latestRemaining < accepted.length) {
    accepted = accepted.sublist(0, latestRemaining);
  }
  // 반환과 자리 예약(importVideos) 사이에 await 가 없게 삭제는 뒤에서
  unawaited(deleteUnanalyzedVideos(videoPaths.sublist(accepted.length)));
  return accepted;
}

/// 분석하지 않는 영상의 임시 사본 삭제
Future<void> deleteUnanalyzedVideos(List<String> videoPaths) async {
  const TemporaryVideoCopies temporaryCopies = TemporaryVideoCopies();
  for (final String path in videoPaths) {
    await temporaryCopies.delete(path);
  }
}

/// 새 영상 1개: 남은 수 확인 > 진행해도 되면 true (경로가 없으면 확인 없이 진행)
/// 샷을 만들기 직전에 부름: 영상을 복사하는 동안 다른 영상이 자리를 썼을 수 있음 (#827)
Future<bool> confirmNewVideo(
  BuildContext context,
  WidgetRef ref,
  String? videoPath,
) async {
  if (videoPath == null) return true;
  final List<String> accepted = await confirmNewVideos(context, ref, <String>[
    videoPath,
  ]);
  return accepted.isNotEmpty;
}

/// 다시 분석 전: 아직 세지 않은 새 영상은 남은 분석 수 안에서, 센 영상은 다시 찾기 무료 1회 (요청만 남기고 결과가 나오면 셈)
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

/// 영상 고르기 전: 오늘 분석을 다 썼으면 안내 > 골라도 되면 true
Future<bool> confirmVideoPicking(BuildContext context, WidgetRef ref) async {
  if (await readRemainingAnalysisCount(ref) != 0) return true;
  return context.mounted && await showDailyLimitSheet(context, ref);
}

/// 고른 샷 다시 분석 전: 영상마다 확인 > 통과한 샷 (막힌 영상마다 안내가 뜨지 않게 첫 거절에서 멈춤)
Future<List<String>> confirmRefinds(
  BuildContext context,
  WidgetRef ref,
  List<String> shotIds,
) async {
  final List<String> acceptedShotIds = <String>[];
  // 아직 대기열에 없는 통과분도 남은 수에서 뺌
  int acceptedNewVideoCount = 0;
  for (final String shotId in shotIds) {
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
