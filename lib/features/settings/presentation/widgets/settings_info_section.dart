import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_config.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/landing_guide_notifier.dart';
import 'package:ballpen_shot/features/intro/presentation/pages/intro_page.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/application/external_link_opener.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/open_source_license_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// "정보" 구역: 처음 안내 다시 보기, 의견 보내기, 별점 남기기, 개인정보처리방침, 오픈소스 라이선스, 앱 버전
class SettingsInfoSection extends ConsumerWidget {
  const SettingsInfoSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    void openPage(Widget page) => Navigator.of(
      context,
    ).push(BsFadeScaleRoute<void>(builder: (BuildContext context) => page));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSectionLabel(texts.infoSection),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.intro,
              title: texts.infoReplayIntro,
              onPressed: () => openPage(const _ReplayIntroPage()),
            ),
            const _ReplayEditorGuideRow(),
            BsListRow(
              icon: BsRowIcons.feedback,
              title: texts.commonSendFeedback,
              onPressed: () => openPage(const FeedbackPage()),
            ),
            // 공식 창은 버튼으로 부르면 안 뜰 수 있어 스토어 후기 페이지를 엶
            BsListRow(
              icon: BsRowIcons.rateApp,
              title: texts.infoRateApp,
              onPressed: () => unawaited(
                ref.read(externalLinkOpenerProvider)(
                  AppConfig.toStoreReviewUri(
                    isApple: defaultTargetPlatform == TargetPlatform.iOS,
                  ),
                ),
              ),
            ),
            BsListRow(
              icon: BsRowIcons.privacyPolicy,
              title: texts.infoPrivacyPolicy,
              onPressed: () => unawaited(
                ref.read(externalLinkOpenerProvider)(
                  // 페이지가 앱과 같은 언어로 열리게
                  AppConfig.toPrivacyPolicyUri(
                    Localizations.localeOf(context).languageCode,
                  ),
                ),
              ),
            ),
            BsListRow(
              icon: BsRowIcons.licenses,
              title: texts.licensesTitle,
              onPressed: () => openPage(const OpenSourceLicensePage()),
            ),
            BsListRow(
              icon: BsRowIcons.appVersion,
              title: texts.infoAppVersion,
              valueText: ref.watch(appVersionProvider).value ?? '',
            ),
          ],
        ),
      ],
    );
  }
}

/// 처음 안내 다시 보기 줄: 누르면 다음 편집 화면에서 안내가 처음부터, 결과를 줄 오른쪽에 표시
class _ReplayEditorGuideRow extends ConsumerStatefulWidget {
  const _ReplayEditorGuideRow();

  @override
  ConsumerState<_ReplayEditorGuideRow> createState() =>
      _ReplayEditorGuideRowState();
}

class _ReplayEditorGuideRowState extends ConsumerState<_ReplayEditorGuideRow> {
  // null: 아직 누르지 않음
  bool? _isReplayRequested;

  Future<void> _onPressed() async {
    final bool isRequested = await LandingGuideNotifier.tryRequestReplay(
      ref.read(appPreferenceStoreProvider),
    );
    if (mounted) setState(() => _isReplayRequested = isRequested);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsListRow(
      icon: BsRowIcons.editorGuide,
      title: texts.infoReplayGuide,
      valueText: switch (_isReplayRequested) {
        null => null,
        true => texts.infoReplayGuideRequested,
        false => texts.infoReplayGuideFailed,
      },
      onPressed: () => unawaited(_onPressed()),
    );
  }
}

/// 소개 다시 보기 화면: 질문에 답하면 바로 설정에 저장, 끝내거나 건너뛰면 돌아감
class _ReplayIntroPage extends StatelessWidget {
  const _ReplayIntroPage();

  @override
  Widget build(BuildContext context) {
    void closePage() => Navigator.of(context).pop();
    return IntroPage(
      isReplay: true,
      onFinished: closePage,
      onSkipped: closePage,
    );
  }
}
