import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/beta_open_notice_service.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';

/// 베타 오픈 공지 대화상자: 첫 화면이 뜬 뒤 본 기록이 없으면 한 번 (버튼 하나)
/// 첫 화면 경로 안에 두어 앱 Navigator 로 띄움
class BetaOpenNoticeHost extends ConsumerStatefulWidget {
  const BetaOpenNoticeHost({super.key, required this.child});

  static const String title = '베타 오픈';
  static const String message = '베타 오픈 기간이라 모든 기능이 무료입니다';
  static const String confirmLabel = '확인';

  final Widget child;

  @override
  ConsumerState<BetaOpenNoticeHost> createState() => _BetaOpenNoticeHostState();
}

class _BetaOpenNoticeHostState extends ConsumerState<BetaOpenNoticeHost> {
  @override
  void initState() {
    super.initState();
    unawaited(_showNoticeIfNotSeen());
  }

  /// 띄울 차례 확인 > 대화상자 > 닫히면 기다리던 안내 진행 (화면이 사라졌으면 바로 닫음 처리)
  Future<void> _showNoticeIfNotSeen() async {
    final BetaOpenNoticeService noticeService = ref.read(
      betaOpenNoticeServiceProvider,
    );
    if (!await noticeService.tryStartShowing()) return;
    if (mounted) {
      await showBsConfirmDialog(
        context: context,
        title: BetaOpenNoticeHost.title,
        message: BetaOpenNoticeHost.message,
        confirmLabel: BetaOpenNoticeHost.confirmLabel,
      );
    }
    noticeService.markClosed();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
