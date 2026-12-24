import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_config.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_guide_notifier.dart';
import 'package:ballpen_shot/features/intro/presentation/pages/intro_page.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/application/external_link_opener.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/open_source_license_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// "정보" 구역: 처음 안내 다시 보기, 의견 보내기, 개인정보처리방침, 오픈소스 라이선스, 앱 버전
class SettingsInfoSection extends ConsumerWidget {
  const SettingsInfoSection({super.key});

  static const String sectionTitle = '정보';
  static const String privacyPolicyTitle = '개인정보처리방침';
  static const String appVersionTitle = '앱 버전';
  static const String replayIntroTitle = '앱 소개 다시 보기';
  static const String replayIntroFinishLabel = '확인';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openPage(Widget page) => Navigator.of(
      context,
    ).push(BsFadeScaleRoute<void>(builder: (BuildContext context) => page));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsSectionLabel(sectionTitle),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.intro,
              title: replayIntroTitle,
              onPressed: () => openPage(const _ReplayIntroPage()),
            ),
            const _ReplayEditorGuideRow(),
            BsListRow(
              icon: BsRowIcons.feedback,
              title: BsLabels.sendFeedback,
              onPressed: () => openPage(const FeedbackPage()),
            ),
            BsListRow(
              icon: BsRowIcons.privacyPolicy,
              title: privacyPolicyTitle,
              onPressed: () => unawaited(
                ref.read(externalLinkOpenerProvider)(
                  Uri.parse(AppConfig.privacyPolicyUrl),
                ),
              ),
            ),
            BsListRow(
              icon: BsRowIcons.licenses,
              title: OpenSourceLicensePage.title,
              onPressed: () => openPage(const OpenSourceLicensePage()),
            ),
            BsListRow(
              icon: BsRowIcons.appVersion,
              title: appVersionTitle,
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
  static const String _title = '처음 안내 다시 보기';
  static const String _requestedValue = '다음 편집에서';
  static const String _failedValue = '다시 눌러 주세요';

  // null: 아직 누르지 않음
  bool? _isReplayRequested;

  Future<void> _onPressed() async {
    final bool isRequested = await EditorGuideNotifier.tryRequestReplay(
      ref.read(appPreferenceStoreProvider),
    );
    if (mounted) setState(() => _isReplayRequested = isRequested);
  }

  @override
  Widget build(BuildContext context) {
    return BsListRow(
      icon: BsRowIcons.editorGuide,
      title: _title,
      valueText: switch (_isReplayRequested) {
        null => null,
        true => _requestedValue,
        false => _failedValue,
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
      finishLabel: SettingsInfoSection.replayIntroFinishLabel,
      onFinished: closePage,
      onSkipped: closePage,
    );
  }
}
