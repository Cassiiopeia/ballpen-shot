import 'package:ballpen_shot/features/intro/application/intro_language.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_style_panels.dart';

/// 첫 실행 선 고르기 판의 문구: 한국어는 앱 기본, 일본어·영어는 여기서
abstract final class IntroLineTexts {
  static TrajectoryStylePanelTexts of(IntroLanguage language) =>
      switch (language) {
        IntroLanguage.korean => _korean,
        IntroLanguage.japanese => _japanese,
        IntroLanguage.english => _english,
      };

  static const TrajectoryStylePanelTexts _korean = TrajectoryStylePanelTexts(
    presetTitle: '선 모양',
    colorTitle: '색',
    thicknessTitle: '두께',
    tailTitle: '꼬리',
    fadeTitle: '자동 페이드',
    fadeDescription: '착지 후 선이 서서히 사라져요',
    moreTitle: '두께·꼬리·페이드',
  );

  static const TrajectoryStylePanelTexts _japanese = TrajectoryStylePanelTexts(
    presetTitle: '線の形',
    colorTitle: '色',
    thicknessTitle: '太さ',
    tailTitle: '尾',
    fadeTitle: '自動フェード',
    fadeDescription: '着地後、線がゆっくり消えます',
    moreTitle: '太さ・尾・フェード',
    thicknessLabels: <String>['細い', '普通', '太い'],
    tailLabels: <String>['全体', '長い', '短い'],
    toPresetName: _toJapanesePresetName,
  );

  static const TrajectoryStylePanelTexts _english = TrajectoryStylePanelTexts(
    presetTitle: 'Line style',
    colorTitle: 'Color',
    thicknessTitle: 'Width',
    tailTitle: 'Tail',
    fadeTitle: 'Auto fade',
    fadeDescription: 'The line fades out after landing',
    moreTitle: 'Width · Tail · Fade',
    thicknessLabels: <String>['Thin', 'Medium', 'Thick'],
    tailLabels: <String>['Full', 'Long', 'Short'],
    toPresetName: _toEnglishPresetName,
  );

  // 프리셋 id > 이름 (없는 id 는 앱 기본 이름)
  static const Map<String, (String, String)> _presetNamesById =
      <String, (String, String)>{
        'tour': ('ツアー', 'Tour'),
        'broadcast_duo': ('中継2色', 'Duo'),
        'clean': ('クリーン', 'Clean'),
        'ballpen': ('ボールペン', 'Ballpen'),
        'highlighter': ('蛍光ペン', 'Marker'),
        'neon': ('ネオン', 'Neon'),
        'chalk': ('チョーク', 'Chalk'),
        'comet': ('彗星', 'Comet'),
        'broadcast': ('中継', 'Broadcast'),
        'sunset': ('夕焼け', 'Sunset'),
        'thin_line': ('細線', 'Thin'),
        'tracer': ('トレーサー', 'Tracer'),
        'meteor': ('流星', 'Meteor'),
        'laser': ('レーザー', 'Laser'),
        'pro_broadcast': ('プロ中継', 'Pro TV'),
        'spark': ('炎', 'Spark'),
        'aurora': ('オーロラ', 'Aurora'),
        'dot': ('ドット', 'Dotted'),
        'gold_line': ('ゴールド', 'Gold'),
      };

  static String _toJapanesePresetName(TrajectoryPreset preset) =>
      _presetNamesById[preset.id]?.$1 ?? preset.name;

  static String _toEnglishPresetName(TrajectoryPreset preset) =>
      _presetNamesById[preset.id]?.$2 ?? preset.name;
}
