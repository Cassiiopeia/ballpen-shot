import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/phrase_line_break.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_ball_stage.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_first_page.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_comparison_table.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_feature_cards.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_fade.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrolled_top_scrim.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/features/pro/application/promo_code_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/promo_code_field.dart';
import 'package:ballpen_shot/features/pro/presentation/promo_code_labels.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 평생 이용권 안내 시트 열기 (설정, 저장 완료, 잠긴 선, 하루 한도가 같이 씀). 반환: 닫을 때 PRO 여부
/// isCodeEntryOpen: 코드 입력 칸을 펼친 채로 엶 (Android)
/// isFromLineChoice: 선을 고르던 자리에서 열림, onPickLines: 구매 직후 선 고르기 화면으로 이동
Future<bool> showProOfferSheet(
  BuildContext context,
  WidgetRef ref, {
  bool isFromLineChoice = false,
  VoidCallback? onPickLines,
  bool isCodeEntryOpen = false,
}) async {
  unawaited(ref.read(proPurchaseProvider.notifier).loadPrice());
  // 시트가 닫힌 뒤에는 ref 를 쓸 수 없을 수 있어 먼저 잡아 둠
  final PromoCodeController promoCode = ref.read(promoCodeProvider.notifier);
  bool shouldPickLines = false;
  await showBsBottomSheet<void>(
    context: context,
    isFullBleed: true,
    fullBleedColor: BsColors.renderStage,
    builder: (BuildContext sheetContext) => ProOfferSheet(
      doneLabel: isFromLineChoice || onPickLines != null
          ? AppLocalizations.of(sheetContext).proPickLines
          : AppLocalizations.of(sheetContext).proDoneConfirm,
      onDone: () {
        shouldPickLines = true;
        Navigator.of(sheetContext).pop();
      },
      canPostpone: onPickLines != null,
      isCodeEntryOpen: isCodeEntryOpen,
    ),
  );
  promoCode.clearNotice();
  if (shouldPickLines && context.mounted) onPickLines?.call();
  return context.mounted && ref.read(featureAccessProvider).isPro;
}

/// 첫 화면: 공에서 선이 솟는 장면 + 이름 + 사는 것 한 줄, 아래로 카드·비교표, 고정 구매 줄
/// 구매가 확인되면 모든 선이 부채로 열리는 화면으로 바뀜
/// 코드 링크: Android 는 구매 버튼 자리에 입력 칸, iOS 는 Apple 시트
/// 큰 글자에서는 구매 상태 안내가 스크롤 안으로 들어가고 고정 영역은 버튼만
class ProOfferSheet extends ConsumerStatefulWidget {
  const ProOfferSheet({
    super.key,
    required this.doneLabel,
    required this.onDone,
    this.canPostpone = false,
    this.isCodeEntryOpen = false,
  });

  final String doneLabel;
  final VoidCallback onDone;
  // true: 선 고르기로 가지 않고 닫는 버튼도 둠
  final bool canPostpone;
  // Android: 코드 입력 칸을 펼친 채로 엶 (설정의 코드 줄)
  final bool isCodeEntryOpen;

  @override
  ConsumerState<ProOfferSheet> createState() => _ProOfferSheetState();
}

class _ProOfferSheetState extends ConsumerState<ProOfferSheet> {
  // 산 뒤 장면의 높이 상한 (화면 높이 비율): 큰 글자 / 보통
  static const double _largeTextSceneFraction = 0.4;
  static const double _ownedSceneFraction = 0.58;
  // 이 글자 배율부터 안내 글을 고정 영역에서 뺌
  static const double _largeTextScale = 1.5;

  late bool _isCodeEntryOpen = widget.isCodeEntryOpen;

  @override
  Widget build(BuildContext context) {
    final bool isPro = ref.watch(featureAccessProvider).isPro;
    return Padding(
      // 키보드가 입력 칸을 가리지 않게
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: isPro ? _buildOwned(context) : _buildOffer(context, ref),
    );
  }

  void _closeCodeEntry() {
    ref.read(promoCodeProvider.notifier).clearNotice();
    setState(() => _isCodeEntryOpen = false);
  }

  /// 코드 링크: Android 는 입력 칸 펼치기, iOS 는 바로 Apple 시트
  void _onCodeLinkPressed() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      setState(() => _isCodeEntryOpen = true);
    } else {
      unawaited(ref.read(promoCodeProvider.notifier).start());
    }
  }

  Widget _buildOffer(BuildContext context, WidgetRef ref) {
    final ProPurchaseState purchase = ref.watch(proPurchaseProvider);
    final String? message =
        toPromoCodeMessage(
          AppLocalizations.of(context),
          ref.watch(promoCodeProvider),
        ) ??
        _toBuyMessage(AppLocalizations.of(context), purchase);
    final bool isLargeText =
        MediaQuery.textScalerOf(context).scale(1) >= _largeTextScale;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 첫 화면 아래는 스크롤, 구매 버튼은 항상 보임
        Flexible(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                Stack(
                  children: <Widget>[
                    BsScrolledTopScrim(
                      child: BsBottomFade(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              ProOfferFirstPage(
                                availableHeight: constraints.maxHeight,
                                isLargeText: isLargeText,
                              ),
                              Padding(
                                padding: const EdgeInsets.all(
                                  BsSpacing.screenEdge,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    BsWordText(
                                      AppLocalizations.of(context).proSubtitle,
                                      textAlign: TextAlign.center,
                                      style: _subtitleStyle,
                                    ),
                                    if (isLargeText &&
                                        message != null) ...<Widget>[
                                      const SizedBox(height: BsSpacing.sm),
                                      // 버튼을 눌러 생긴 안내만 보이는 자리로 스크롤
                                      _ScrolledNotice(
                                        message: message,
                                        shouldReveal:
                                            purchase.isPending ||
                                            purchase.notice != ProNotice.none,
                                      ),
                                    ],
                                    const SizedBox(height: BsSpacing.lg),
                                    const ProFeatureCards(),
                                    const SizedBox(height: BsSpacing.md),
                                    const ProComparisonTable(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: BsSpacing.lg,
                      right: BsSpacing.md,
                      child: BsIconButton(
                        icon: Icons.close_rounded,
                        semanticLabel: AppLocalizations.of(context).commonClose,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
          ),
        ),
        _buildBuyBar(context, ref, message: isLargeText ? null : message),
      ],
    );
  }

  static final TextStyle _subtitleStyle = BsTypography.body.copyWith(
    color: BsColors.textSecondary,
  );

  /// 구매 상태 안내 (없으면 null)
  String? _toNoticeMessage(AppLocalizations texts, ProNotice notice) =>
      switch (notice) {
        ProNotice.none => null,
        ProNotice.pending => texts.proNoticePending,
        ProNotice.failed => texts.proNoticeFailed,
        ProNotice.restoreNotFound => texts.proNoticeRestoreNotFound,
        ProNotice.restoreFailed => texts.proNoticeRestoreFailed,
        ProNotice.restoreChecking => texts.proNoticeRestoreChecking,
      };

  /// 구매 줄 안내: 구매 상태 > 가격을 못 읽음 (없으면 null)
  String? _toBuyMessage(AppLocalizations texts, ProPurchaseState purchase) =>
      _toNoticeMessage(
        texts,
        purchase.isPending ? ProNotice.pending : purchase.notice,
      ) ??
      (purchase.price == null && !purchase.isPriceLoading
          ? texts.proUnavailable
          : null);

  Widget _buildBuyBar(
    BuildContext context,
    WidgetRef ref, {
    required String? message,
  }) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final ProPurchaseState purchase = ref.watch(proPurchaseProvider);
    final ProPurchaseController controller = ref.read(
      proPurchaseProvider.notifier,
    );
    final String? price = purchase.price;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.screenEdge,
        BsSpacing.sm,
        BsSpacing.screenEdge,
        BsSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (message != null) ...<Widget>[
            BsWordText(
              message,
              textAlign: TextAlign.center,
              style: BsTypography.meta,
            ),
            const SizedBox(height: BsSpacing.sm),
          ],
          if (_isCodeEntryOpen)
            PromoCodeField(
              onApply: (String code) => unawaited(
                ref.read(promoCodeProvider.notifier).start(code: code),
              ),
            )
          else
            BsPillButton(
              label: switch ((price, purchase.isPriceLoading)) {
                _ when purchase.isPending => texts.proPending,
                (_, true) => texts.proLoadingPrice,
                (null, _) => texts.proRetryPrice,
                (final String loaded, _) => texts.proBuy(loaded),
              },
              isExpanded: true,
              isPrimary: true,
              // 큰 글자에서 가격이 잘리지 않게 줄여서 맞춤
              // 대기 중에는 다시 결제할 수 없음 (중복 결제 방지)
              onPressed:
                  purchase.isPending ||
                      purchase.isBusy ||
                      purchase.isPriceLoading
                  ? null
                  : price == null
                  ? controller.loadPrice
                  : controller.buy,
            ),
          // 큰 글자에서는 두 줄로 내려감
          Wrap(
            alignment: WrapAlignment.center,
            spacing: BsSpacing.md,
            children: <Widget>[
              BsPillButton(
                label: texts.proRestore,
                isTextOnly: true,
                onPressed: purchase.isBusy ? null : controller.restore,
              ),
              // 입력 칸을 펼친 뒤에는 구매 버튼으로 돌아가는 취소
              BsPillButton(
                label: _isCodeEntryOpen
                    ? texts.commonCancel
                    : texts.proCodeLink,
                isTextOnly: true,
                onPressed: _isCodeEntryOpen
                    ? _closeCodeEntry
                    : _onCodeLinkPressed,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOwned(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final double sceneHeight = math.min(
      BsSizes.proCelebrationHeight,
      MediaQuery.sizeOf(context).height *
          (MediaQuery.textScalerOf(context).scale(1) >= _largeTextScale
              ? _largeTextSceneFraction
              : _ownedSceneFraction),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: BsBottomFade(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: sceneHeight,
                    child: const ProBallStage(isFanned: true),
                  ),
                  const SizedBox(height: BsSpacing.md),
                  const Center(child: BsProMark(height: BsSizes.proMarkHeight)),
                  const SizedBox(height: BsSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: BsSpacing.screenEdge,
                    ),
                    child: Text(
                      PhraseLineBreak.apply(texts.proOwnedTitle),
                      semanticsLabel: texts.proOwnedTitle,
                      textAlign: TextAlign.center,
                      style: BsTypography.stageTitle,
                    ),
                  ),
                  const SizedBox(height: BsSpacing.xs),
                  BsWordText(
                    texts.proOwnedSubtitle,
                    textAlign: TextAlign.center,
                    style: BsTypography.stageBody,
                  ),
                  const SizedBox(height: BsSpacing.xl),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BsPillButton(
                label: widget.doneLabel,
                isExpanded: true,
                isPrimary: true,
                onPressed: widget.onDone,
              ),
              if (widget.canPostpone)
                BsPillButton(
                  label: texts.proPostpone,
                  isExpanded: true,
                  isTextOnly: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              const SizedBox(height: BsSpacing.sm),
            ],
          ),
        ),
      ],
    );
  }
}

/// 스크롤 안의 구매 안내: shouldReveal 이면 새 문구가 보이게 스크롤
class _ScrolledNotice extends StatefulWidget {
  const _ScrolledNotice({required this.message, required this.shouldReveal});

  final String message;
  final bool shouldReveal;

  @override
  State<_ScrolledNotice> createState() => _ScrolledNoticeState();
}

class _ScrolledNoticeState extends State<_ScrolledNotice> {
  // 화면 가운데쯤에 둠 (아래 끝 흐림에 걸리지 않게)
  static const double _revealAlignment = 0.5;

  @override
  void initState() {
    super.initState();
    _revealAfterLayout();
  }

  @override
  void didUpdateWidget(_ScrolledNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message != oldWidget.message) _revealAfterLayout();
  }

  void _revealAfterLayout() {
    if (!widget.shouldReveal) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignment: _revealAlignment,
          duration: BsMotion.resolve(context, BsMotion.normal),
          curve: BsMotion.curve,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) =>
      BsWordText(widget.message, style: BsTypography.meta);
}
